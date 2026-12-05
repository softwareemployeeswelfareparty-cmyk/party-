// ==============================================================================
// PHASE 10: Permanent Account Deletion & Complete Data Removal Edge Function
// Performs idempotent, server-side permanent deletion:
//   1. Authenticate caller + verify explicit confirmation
//   2. Immediately revoke access (account_status='deleting', ban auth user, delete device tokens)
//   3. Notify Leaders / Members + mark unfinished tasks as reassignment_required
//      + handle authorized Leader ownership transfer or Team Archival
//   4. Purge personal Storage files (task-media bucket)
//   5. Purge all personal DB rows & release unique @handle without cascading
//      shared team records belonging to other users
//   6. Delete Supabase Auth account permanently via Admin API so same email can
//      re-register later with a brand-new user ID and fresh handle creation.
// ==============================================================================

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.7";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

interface DeleteAccountPayload {
  confirmText?: string;
  transferToUserId?: string | null;
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return new Response(JSON.stringify({ success: false, error: "Authentication required" }), {
      status: 401,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  // Verify caller using their JWT (never trust client-supplied user_id)
  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser();
  if (userErr || !userData?.user) {
    return new Response(JSON.stringify({ success: false, error: "Invalid or expired session" }), {
      status: 401,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const userId = userData.user.id;
  const supabaseAdmin = createClient(supabaseUrl, serviceKey);

  let payload: DeleteAccountPayload = {};
  try {
    payload = await req.json();
  } catch {
    payload = {};
  }

  if ((payload.confirmText || "").trim().toUpperCase() !== "DELETE") {
    return new Response(
      JSON.stringify({ success: false, error: "Confirmation text 'DELETE' is required." }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }

  const updateJob = async (status: string, extra: Record<string, unknown> = {}) => {
    await supabaseAdmin.from("account_deletion_jobs").upsert(
      {
        user_id: userId,
        status,
        updated_at: new Date().toISOString(),
        ...extra,
      },
      { onConflict: "user_id" },
    );
  };

  try {
    // Check if an idempotent deletion already completed
    const { data: existingJob } = await supabaseAdmin
      .from("account_deletion_jobs")
      .select("status")
      .eq("user_id", userId)
      .maybeSingle();

    if (existingJob?.status === "completed") {
      return new Response(
        JSON.stringify({ success: true, status: "completed", alreadyDeleted: true }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    // --------------------------------------------------------------------------
    // STEP 1: IMMEDIATE ACCESS REVOCATION
    // --------------------------------------------------------------------------
    await updateJob("initiated");

    await supabaseAdmin
      .from("profiles")
      .update({
        account_status: "deleting",
        deleted_at: new Date().toISOString(),
        deletion_requested_at: new Date().toISOString(),
      })
      .eq("id", userId);

    await supabaseAdmin.from("device_tokens").delete().eq("user_id", userId);

    // Immediately ban user in Auth so no refresh token or session can operate during cleanup
    await supabaseAdmin.auth.admin.updateUserById(userId, { ban_duration: "876000h" });

    await updateJob("revoked");

    // --------------------------------------------------------------------------
    // STEP 2: NOTIFY AFFECTED LEADERS / MEMBERS & HANDLE TASKS / OWNERSHIP
    // --------------------------------------------------------------------------
    const { data: profile } = await supabaseAdmin
      .from("profiles")
      .select("id, role, photo_url")
      .eq("id", userId)
      .maybeSingle();

    // 2A. Handle teams where user is an active MEMBER
    const { data: memberships } = await supabaseAdmin
      .from("team_members")
      .select("team_id, teams:team_id(id, leader_id, team_name)")
      .eq("member_id", userId)
      .eq("status", "active");

    const notifiedLeaders = new Set<string>();
    for (const mem of memberships || []) {
      const teamObj = (mem as any).teams;
      if (teamObj?.leader_id && teamObj.leader_id !== userId && !notifiedLeaders.has(teamObj.leader_id)) {
        notifiedLeaders.add(teamObj.leader_id);
        await supabaseAdmin.from("notifications").insert({
          user_id: teamObj.leader_id,
          team_id: teamObj.id,
          type: "member_deleted",
          title: "Team Member Removed",
          body: "One of your team members has permanently deleted their account and is no longer part of your team.",
        });
      }
    }

    // 2B. Handle member's existing task assignments
    const { data: userAssignments } = await supabaseAdmin
      .from("task_assignments")
      .select("id, task_id, status, is_completed, tasks:task_id(id, team_id, title, share_token)")
      .eq("member_id", userId);

    for (const assign of userAssignments || []) {
      const a = assign as any;
      const isFinished = a.is_completed === true || a.status === "completed" || a.status === "submitted";
      if (!isFinished) {
        // Mark unfinished assignment as requiring reassignment & detach deleted member_id
        await supabaseAdmin
          .from("task_assignments")
          .update({
            member_id: null,
            status: "reassignment_required",
            requires_reassignment: true,
            progress_notes: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", a.id);

        if (a.tasks?.team_id) {
          const { data: teamRow } = await supabaseAdmin
            .from("teams")
            .select("leader_id")
            .eq("id", a.tasks.team_id)
            .maybeSingle();
          if (teamRow?.leader_id && teamRow.leader_id !== userId) {
            await supabaseAdmin.from("notifications").insert({
              user_id: teamRow.leader_id,
              team_id: a.tasks.team_id,
              type: "task_reassignment",
              title: "Task Reassignment Required",
              body: `Task "${a.tasks.title}" requires reassignment to another active team member.`,
              deep_link: `tvktracker://task/${a.tasks.share_token || a.tasks.id}`,
            });
          }
        }
      } else {
        await supabaseAdmin.from("task_assignments").delete().eq("id", a.id);
      }
    }

    // 2C. Handle teams where user is LEADER (Phase 10D)
    const { data: ownedTeams } = await supabaseAdmin
      .from("teams")
      .select("id, team_name")
      .eq("leader_id", userId)
      .is("deleted_at", null);

    for (const team of ownedTeams || []) {
      const { data: activeMembers } = await supabaseAdmin
        .from("team_members")
        .select("member_id")
        .eq("team_id", team.id)
        .eq("status", "active");

      const activeIds = (activeMembers || []).map((m: any) => m.member_id).filter((id: string) => id !== userId);

      // Notify all active members of the team
      for (const memberId of activeIds) {
        await supabaseAdmin.from("notifications").insert({
          user_id: memberId,
          team_id: team.id,
          type: "leader_deleted",
          title: "Team Leader Account Deleted",
          body: `Your team leader for "${team.team_name}" has permanently deleted their account.`,
        });
      }

      const transferTarget = payload.transferToUserId?.trim();
      if (transferTarget && activeIds.includes(transferTarget)) {
        // Authorized ownership transfer to chosen active member
        await supabaseAdmin
          .from("teams")
          .update({
            leader_id: transferTarget,
            deputy_id: null,
            updated_at: new Date().toISOString(),
          })
          .eq("id", team.id);

        await supabaseAdmin
          .from("profiles")
          .update({ role: "leader", updated_at: new Date().toISOString() })
          .eq("id", transferTarget);

        await supabaseAdmin
          .from("team_members")
          .delete()
          .eq("team_id", team.id)
          .eq("member_id", transferTarget);

        await supabaseAdmin.from("notifications").insert({
          user_id: transferTarget,
          team_id: team.id,
          type: "team_ownership",
          title: "Team Ownership Transferred",
          body: `You are now the authorized Team Leader of "${team.team_name}".`,
        });
      } else {
        // No authorized transfer target -> archive team & prevent new task assignments
        await supabaseAdmin
          .from("teams")
          .update({
            leader_id: null,
            deputy_id: null,
            is_archived: true,
            archived_at: new Date().toISOString(),
            updated_at: new Date().toISOString(),
          })
          .eq("id", team.id);
      }
    }

    await updateJob("notified");

    // --------------------------------------------------------------------------
    // STEP 3: STORAGE CLEANUP (Remove user's uploaded media & attachments)
    // --------------------------------------------------------------------------
    const { data: userAttachments } = await supabaseAdmin
      .from("task_attachments")
      .select("id, file_path")
      .eq("uploader_id", userId);

    const attachmentPaths = (userAttachments || []).map((a: any) => a.file_path).filter(Boolean);
    if (attachmentPaths.length > 0) {
      const { error: storageErr } = await supabaseAdmin.storage
        .from("task-media")
        .remove(attachmentPaths);
      if (storageErr) {
        throw new Error(`Storage cleanup failed: ${storageErr.message}`);
      }
    }

    await supabaseAdmin.from("task_attachments").delete().eq("uploader_id", userId);

    if (profile?.photo_url && profile.photo_url.includes("task-media/")) {
      const pathPart = profile.photo_url.split("task-media/")[1];
      if (pathPart) {
        await supabaseAdmin.storage.from("task-media").remove([pathPart]);
      }
    }

    await updateJob("storage_cleaned", {
      step_details: { removed_storage_objects: attachmentPaths.length },
    });

    // --------------------------------------------------------------------------
    // STEP 4: COMPLETE PERSONAL DATABASE CLEANUP (Releases handle & personal data)
    // --------------------------------------------------------------------------
    await supabaseAdmin.from("team_members").delete().eq("member_id", userId);
    await supabaseAdmin.from("team_invites_requests").delete().or(`sender_id.eq.${userId},recipient_id.eq.${userId}`);
    await supabaseAdmin.from("user_blocks").delete().or(`blocker_id.eq.${userId},blocked_id.eq.${userId}`);
    await supabaseAdmin.from("user_reports").delete().or(`reporter_id.eq.${userId},reported_id.eq.${userId}`);
    await supabaseAdmin.from("notifications").delete().eq("user_id", userId);
    await supabaseAdmin.from("profile_view_logs").delete().or(`viewer_id.eq.${userId},viewed_profile_id.eq.${userId}`);
    await supabaseAdmin.from("profile_edit_requests").delete().eq("user_id", userId);
    await supabaseAdmin.from("task_submissions").delete().eq("member_id", userId);
    await supabaseAdmin.from("announcement_reads").delete().eq("user_id", userId);
    await supabaseAdmin.from("event_rsvps").delete().eq("user_id", userId);
    await supabaseAdmin.from("user_badges").delete().eq("user_id", userId);
    await supabaseAdmin.from("points_ledger").delete().eq("user_id", userId);
    await supabaseAdmin.from("device_tokens").delete().eq("user_id", userId);

    // Preserve shared team records while stripping personal ownership references
    await supabaseAdmin.from("tasks").update({ creator_id: null }).eq("creator_id", userId);
    await supabaseAdmin.from("announcements").update({ sender_id: null }).eq("sender_id", userId);
    await supabaseAdmin.from("events").update({ creator_id: null }).eq("creator_id", userId);
    await supabaseAdmin.from("audit_logs").update({ actor_id: null }).eq("actor_id", userId);
    await supabaseAdmin.from("teams").update({ deputy_id: null }).eq("deputy_id", userId);

    // Delete personal profile row (releases unique @handle for future use)
    const { error: profileDelErr } = await supabaseAdmin.from("profiles").delete().eq("id", userId);
    if (profileDelErr) {
      throw new Error(`Profile deletion failed: ${profileDelErr.message}`);
    }

    await updateJob("db_cleaned");

    // --------------------------------------------------------------------------
    // STEP 5: PERMANENTLY DELETE SUPABASE AUTH ACCOUNT
    // --------------------------------------------------------------------------
    const { error: authDelErr } = await supabaseAdmin.auth.admin.deleteUser(userId);
    if (authDelErr) {
      throw new Error(`Auth account deletion failed: ${authDelErr.message}`);
    }

    // Verify Auth deletion actually took effect
    const { data: verifyAuth } = await supabaseAdmin.auth.admin.getUserById(userId);
    if (verifyAuth?.user) {
      throw new Error("Auth account still present after deleteUser call");
    }

    await updateJob("completed", {
      error_message: null,
      step_details: {
        removed_storage_objects: attachmentPaths.length,
        verified_profile_deleted: true,
        verified_auth_deleted: true,
      },
    });

    return new Response(
      JSON.stringify({
        success: true,
        status: "completed",
        message: "Account and all personal data permanently deleted.",
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (err: any) {
    console.error("Permanent Account Deletion Error:", err);
    await updateJob("failed", { error_message: err?.message || "Unknown deletion failure" });

    return new Response(
      JSON.stringify({
        success: false,
        status: "failed",
        error: err?.message || "Account deletion incomplete. Safe retry supported.",
      }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }
});
