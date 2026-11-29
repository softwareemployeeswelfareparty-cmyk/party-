// ==============================================================================
// Check Reminders Edge Function (pg_cron Scheduled Job)
// Finds active tasks with upcoming deadlines (e.g. 24h and 2h before)
// Dispatches targeted reminders ONLY to members who have NOT finished their submissions.
// ==============================================================================

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.7";

serve(async (req: Request) => {
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    const now = new Date();

    // Query active tasks that have not passed deadline
    const { data: tasks, error: tasksError } = await supabase
      .from("tasks")
      .select("id, title, deadline, reminders_config, team_id")
      .is("deleted_at", null)
      .gt("deadline", now.toISOString());

    if (tasksError) throw tasksError;

    let reminderSentCount = 0;

    for (const task of tasks || []) {
      const deadline = new Date(task.deadline);
      const hoursUntilDeadline = (deadline.getTime() - now.getTime()) / (1000 * 60 * 60);

      const reminderHours: number[] = task.reminders_config || [24, 2];

      for (const targetHour of reminderHours) {
        // Window check: ± 15 minutes of the target reminder threshold
        if (Math.abs(hoursUntilDeadline - targetHour) <= 0.25) {
          // Find assigned members who have NOT submitted or been approved
          const { data: assignments } = await supabase
            .from("task_assignments")
            .select("member_id")
            .eq("task_id", task.id);

          const assignedMemberIds = (assignments || []).map((a: any) => a.member_id);
          if (assignedMemberIds.length === 0) continue;

          const { data: completedSubs } = await supabase
            .from("task_submissions")
            .select("member_id")
            .eq("task_id", task.id)
            .eq("status", "approved");

          const completedMemberIds = new Set((completedSubs || []).map((s: any) => s.member_id));
          const pendingMemberIds = assignedMemberIds.filter((id: string) => !completedMemberIds.has(id));

          if (pendingMemberIds.length > 0) {
            // Invoke fcm-push function internally
            await fetch(`${supabaseUrl}/functions/v1/fcm-push`, {
              method: "POST",
              headers: {
                "Authorization": `Bearer ${supabaseServiceKey}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                userIds: pendingMemberIds,
                channel: "reminders",
                title: `பணி நினைவூட்டல்: ${task.title}`,
                body: `இப்பணியை முடிக்க இன்னும் ${Math.round(targetHour)} மணிநேரம் மட்டுமே உள்ளது. விரைந்து முடிக்கவும்.`,
                deepLink: `tvktracker://task/${task.id}`,
                data: { taskId: task.id },
              }),
            });
            reminderSentCount += pendingMemberIds.length;
          }
        }
      }
    }

    return new Response(JSON.stringify({ processedTasks: tasks?.length || 0, remindersDispatched: reminderSentCount }), {
      headers: { "Content-Type": "application/json" },
      status: 200,
    });
  } catch (error: any) {
    console.error("Check Reminders Error:", error);
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { "Content-Type": "application/json" },
      status: 500,
    });
  }
});
