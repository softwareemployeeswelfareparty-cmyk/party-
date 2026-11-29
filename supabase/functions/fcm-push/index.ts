// ==============================================================================
// Firebase Cloud Messaging (HTTP v1 API) Edge Function
// Handles targeted push notifications with Android notification channels,
// quiet hours check, deep linking, and automatic invalid token pruning.
// ==============================================================================

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.7";

interface PushPayload {
  userIds?: string[];
  teamId?: string;
  channel: "tasks" | "reminders" | "announcements" | "events";
  title: string;
  body: string;
  deepLink?: string; // e.g. "tvktracker://task/UUID"
  data?: Record<string, string>;
}

// Generate Google OAuth2 Access Token from Service Account JSON
async function getGoogleAccessToken(serviceAccount: any): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const jwtHeader = { alg: "RS256", typ: "JWT" };
  const jwtClaimSet = {
    iss: serviceAccount.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    exp: now + 3600,
    iat: now,
  };

  const toBase64Url = (obj: any) =>
    btoa(JSON.stringify(obj))
      .replace(/=/g, "")
      .replace(/\+/g, "-")
      .replace(/\//g, "_");

  const headerB64 = toBase64Url(jwtHeader);
  const claimB64 = toBase64Url(jwtClaimSet);
  const unsignedToken = `${headerB64}.${claimB64}`;

  // Sign with RSA Private Key
  const pem = serviceAccount.private_key;
  const binaryDer = pemToBinary(pem);
  const key = await crypto.subtle.importKey(
    "pkcs8",
    binaryDer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedToken)
  );

  const sigB64 = btoa(String.fromCharCode(...new Uint8Array(signature)))
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");

  const jwt = `${unsignedToken}.${sigB64}`;

  // Exchange JWT for access token
  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  const tokenData = await tokenRes.json();
  if (!tokenRes.ok) throw new Error(`OAuth error: ${JSON.stringify(tokenData)}`);
  return tokenData.access_token;
}

function pemToBinary(pem: string): Uint8Array {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

serve(async (req: Request) => {
  try {
    const payload: PushPayload = await req.json();
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const fcmServiceAccountRaw = Deno.env.get("FCM_SERVICE_ACCOUNT");

    if (!fcmServiceAccountRaw) {
      console.warn("FCM_SERVICE_ACCOUNT secret not configured in Supabase. Returning mock ok.");
      return new Response(JSON.stringify({ success: true, mocked: true }), {
        headers: { "Content-Type": "application/json" },
        status: 200,
      });
    }

    const serviceAccount = JSON.parse(fcmServiceAccountRaw);
    const projectId = serviceAccount.project_id;
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // 1. Fetch Target Users and Check Quiet Hours
    let targetUserIds = payload.userIds || [];
    if (targetUserIds.length === 0 && payload.teamId) {
      const { data: teamMembers } = await supabase
        .from("team_members")
        .select("member_id")
        .eq("team_id", payload.teamId)
        .eq("status", "active");
      targetUserIds = (teamMembers || []).map((m: any) => m.member_id);
    }

    if (targetUserIds.length === 0) {
      return new Response(JSON.stringify({ sent: 0, reason: "No target users" }), {
        headers: { "Content-Type": "application/json" },
      });
    }

    // Filter by preferences & quiet hours
    const { data: profiles } = await supabase
      .from("profiles")
      .select("id, quiet_hours_start, quiet_hours_end, notifications_enabled")
      .in("id", targetUserIds);

    const now = new Date();
    const currentHours = now.getHours();
    const currentMinutes = now.getMinutes();
    const currentTimeVal = currentHours * 60 + currentMinutes;

    const allowedUserIds = (profiles || [])
      .filter((p: any) => {
        if (!p.notifications_enabled) return false;
        if (p.quiet_hours_start && p.quiet_hours_end) {
          const [sH, sM] = p.quiet_hours_start.split(":").map(Number);
          const [eH, eM] = p.quiet_hours_end.split(":").map(Number);
          const startVal = sH * 60 + sM;
          const endVal = eH * 60 + eM;
          if (startVal < endVal) {
            if (currentTimeVal >= startVal && currentTimeVal <= endVal) return false;
          } else {
            // Over midnight
            if (currentTimeVal >= startVal || currentTimeVal <= endVal) return false;
          }
        }
        return true;
      })
      .map((p: any) => p.id);

    if (allowedUserIds.length === 0) {
      return new Response(JSON.stringify({ sent: 0, reason: "Quiet hours or notifications disabled" }), {
        headers: { "Content-Type": "application/json" },
      });
    }

    // 2. Fetch Device Tokens
    const { data: deviceTokens } = await supabase
      .from("device_tokens")
      .select("id, user_id, token")
      .in("user_id", allowedUserIds);

    if (!deviceTokens || deviceTokens.length === 0) {
      return new Response(JSON.stringify({ sent: 0, reason: "No device tokens found" }), {
        headers: { "Content-Type": "application/json" },
      });
    }

    // 3. Acquire Google OAuth2 token
    const accessToken = await getGoogleAccessToken(serviceAccount);
    const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`;

    let successCount = 0;
    const invalidTokenIds: string[] = [];

    // 4. Send HTTP v1 Message per Token
    for (const dt of deviceTokens) {
      const fcmMessage = {
        message: {
          token: dt.token,
          notification: {
            title: payload.title,
            body: payload.body,
          },
          data: {
            channel_id: payload.channel,
            deep_link: payload.deepLink || "",
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            ...payload.data,
          },
          android: {
            priority: "high",
            notification: {
              channel_id: payload.channel, // Tasks, Reminders, Announcements
              sound: "default",
              default_sound: true,
              default_vibrate_timings: true,
            },
          },
        },
      };

      const res = await fetch(fcmEndpoint, {
        method: "POST",
        headers: {
          "Authorization": `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(fcmMessage),
      });

      if (res.ok) {
        successCount++;
      } else {
        const errJson = await res.json();
        const errorCode = errJson?.error?.details?.[0]?.errorCode || errJson?.error?.status;
        // Clean up invalid or expired tokens
        if (errorCode === "UNREGISTERED" || errorCode === "INVALID_ARGUMENT") {
          invalidTokenIds.push(dt.id);
        }
      }
    }

    // Prune invalid tokens
    if (invalidTokenIds.length > 0) {
      await supabase.from("device_tokens").delete().in("id", invalidTokenIds);
    }

    return new Response(
      JSON.stringify({ sent: successCount, total: deviceTokens.length, pruned: invalidTokenIds.length }),
      { headers: { "Content-Type": "application/json" }, status: 200 }
    );
  } catch (error: any) {
    console.error("FCM Push Error:", error);
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { "Content-Type": "application/json" },
      status: 500,
    });
  }
});
