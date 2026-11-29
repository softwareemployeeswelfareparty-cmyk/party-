// ==============================================================================
// Supabase Send Email Hook Edge Function
// Handles Auth OTP emails for Sign-up and Sign-in flows
// Renders Party-Themed bilingual HTML templates and dispatches via Gmail SMTP
// ==============================================================================

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.7";

// Interface for pluggable email transports (Gmail SMTP, Resend, Brevo)
export interface EmailOptions {
  to: string;
  subject: string;
  html: string;
  fromName: string;
  fromEmail: string;
}

export interface EmailSender {
  send(options: EmailOptions): Promise<void>;
}

// 1. Gmail SMTP Implementation using STARTTLS / TLS
export class GmailSmtpSender implements EmailSender {
  private user: string;
  private pass: string;

  constructor(user: string, pass: string) {
    this.user = user;
    this.pass = pass;
  }

  async send(options: EmailOptions): Promise<void> {
    // In Deno / Edge Functions, we can connect to smtp.gmail.com on port 465 (Direct TLS) or 587 (STARTTLS)
    // For universal serverless compatibility, we establish secure TLS socket to port 465
    const conn = await Deno.connectTls({
      hostname: "smtp.gmail.com",
      port: 465,
    });

    const encoder = new TextEncoder();
    const decoder = new TextDecoder();

    const readResponse = async (): Promise<string> => {
      const buffer = new Uint8Array(4096);
      const n = await conn.read(buffer);
      if (n === null) return "";
      return decoder.decode(buffer.subarray(0, n));
    };

    const sendCommand = async (cmd: string): Promise<string> => {
      await conn.write(encoder.encode(cmd + "\r\n"));
      return await readResponse();
    };

    try {
      await readResponse(); // greeting
      await sendCommand(`EHLO localhost`);
      
      // AUTH LOGIN
      await sendCommand("AUTH LOGIN");
      await sendCommand(btoa(this.user));
      const authRes = await sendCommand(btoa(this.pass));
      if (!authRes.startsWith("235")) {
        throw new Error(`SMTP Authentication failed: ${authRes}`);
      }

      await sendCommand(`MAIL FROM:<${this.user}>`);
      await sendCommand(`RCPT TO:<${options.to}>`);
      await sendCommand("DATA");

      const mimeMessage = [
        `From: "${options.fromName}" <${this.user}>`,
        `To: <${options.to}>`,
        `Subject: =?UTF-8?B?${btoa(unescape(encodeURIComponent(options.subject)))}?=`,
        `MIME-Version: 1.0`,
        `Content-Type: text/html; charset=UTF-8`,
        `Content-Transfer-Encoding: base64`,
        ``,
        btoa(unescape(encodeURIComponent(options.html))),
        `.`
      ].join("\r\n");

      const dataRes = await sendCommand(mimeMessage);
      if (!dataRes.startsWith("250")) {
        throw new Error(`SMTP DATA delivery error: ${dataRes}`);
      }

      await sendCommand("QUIT");
    } finally {
      try { conn.close(); } catch (_) { /* ignore */ }
    }
  }
}

// 2. Alternative Pluggable Providers (Resend / Brevo)
export class ResendSender implements EmailSender {
  private apiKey: string;
  constructor(apiKey: string) { this.apiKey = apiKey; }

  async send(options: EmailOptions): Promise<void> {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${this.apiKey}`,
        "Content-Type": "application/json"
      },
      body: JSON.stringify({
        from: `${options.fromName} <${options.fromEmail}>`,
        to: [options.to],
        subject: options.subject,
        html: options.html
      })
    });
    if (!res.ok) throw new Error(`Resend API Error: ${await res.text()}`);
  }
}

// Party theme color and token definitions
const PARTY_THEMES: Record<string, any> = {
  "default": {
    name_en: "Political Party Platform",
    name_ta: "கட்சி மேலாண்மை தளம்",
    primary_color: "#800020",
    secondary_color: "#FFD700",
    gradient_start: "#800020",
    gradient_end: "#B71C1C",
    accent_color: "#D4AF37",
    badge_bg: "#FFF9E6",
    badge_text: "#800020"
  },
  "TVK": {
    name_en: "Tamilaga Vettri Kazhagam",
    name_ta: "தமிழக வெற்றிக் கழகம்",
    primary_color: "#800020",
    secondary_color: "#FFD700",
    gradient_start: "#800020",
    gradient_end: "#A00028",
    accent_color: "#FFD700",
    badge_bg: "#FFF8E1",
    badge_text: "#800020"
  },
  "DMK": {
    name_en: "Dravida Munnetra Kazhagam",
    name_ta: "திராவிட முன்னேற்றக் கழகம்",
    primary_color: "#000000",
    secondary_color: "#E50914",
    gradient_start: "#1A1A1A",
    gradient_end: "#D32F2F",
    accent_color: "#E50914",
    badge_bg: "#FFEBEE",
    badge_text: "#C62828"
  },
  "AIADMK": {
    name_en: "All India Anna Dravida Munnetra Kazhagam",
    name_ta: "அனைத்திந்திய அண்ணா திராவிட முன்னேற்றக் கழகம்",
    primary_color: "#1B5E20",
    secondary_color: "#D32F2F",
    gradient_start: "#1B5E20",
    gradient_end: "#2E7D32",
    accent_color: "#D32F2F",
    badge_bg: "#E8F5E9",
    badge_text: "#1B5E20"
  },
  "BJP": {
    name_en: "Bharatiya Janata Party",
    name_ta: "பாரதிய ஜனதா கட்சி",
    primary_color: "#FF9933",
    secondary_color: "#138808",
    gradient_start: "#FF9933",
    gradient_end: "#E67E22",
    accent_color: "#138808",
    badge_bg: "#FFF3E0",
    badge_text: "#E65100"
  },
  "INC": {
    name_en: "Indian National Congress",
    name_ta: "இந்திய தேசிய காங்கிரஸ்",
    primary_color: "#0055A5",
    secondary_color: "#388E3C",
    gradient_start: "#0055A5",
    gradient_end: "#1976D2",
    accent_color: "#388E3C",
    badge_bg: "#E3F2FD",
    badge_text: "#0D47A1"
  },
  "NTK": {
    name_en: "Naam Tamilar Katchi",
    name_ta: "நாம் தமிழர் கட்சி",
    primary_color: "#B71C1C",
    secondary_color: "#FBC02D",
    gradient_start: "#B71C1C",
    gradient_end: "#D32F2F",
    accent_color: "#FBC02D",
    badge_bg: "#FFEBEE",
    badge_text: "#B71C1C"
  },
  "PMK": {
    name_en: "Pattali Makkal Katchi",
    name_ta: "பாட்டாளி மக்கள் கட்சி",
    primary_color: "#F57F17",
    secondary_color: "#1565C0",
    gradient_start: "#F57F17",
    gradient_end: "#FBC02D",
    accent_color: "#1565C0",
    badge_bg: "#FFFDE7",
    badge_text: "#F57F17"
  }
};

// HTML Template Generators
function renderSignupTemplate(tokens: Record<string, string>): string {
  return `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
</head>
<body style="margin: 0; padding: 20px 0; background-color: #F4F6F9; font-family: 'Helvetica Neue', Helvetica, Arial, sans-serif;">
  <table width="100%" border="0" cellpadding="0" cellspacing="0">
    <tr>
      <td align="center">
        <table width="560" border="0" cellpadding="0" cellspacing="0" style="background-color: #ffffff; border-radius: 12px; overflow: hidden; box-shadow: 0 4px 20px rgba(0,0,0,0.08); border: 1px solid #E2E8F0;">
          <tr>
            <td style="background: linear-gradient(135deg, ${tokens.GRADIENT_START} 0%, ${tokens.GRADIENT_END} 100%); background-color: ${tokens.PRIMARY_COLOR}; padding: 32px 24px; text-align: center;">
              <div style="display: inline-block; padding: 4px 14px; background-color: rgba(255,255,255,0.2); border-radius: 20px; font-size: 12px; color: #FFFFFF; font-weight: 600; margin-bottom: 8px;">
                சுயாதீன களப்பணி தளம் &bull; Independent Field Platform
              </div>
              <h1 style="margin: 6px 0 0 0; color: #FFFFFF; font-size: 24px; font-weight: 700;">${tokens.PARTY_NAME_TA}</h1>
              <p style="margin: 4px 0 0 0; color: rgba(255,255,255,0.9); font-size: 15px;">${tokens.PARTY_NAME_EN}</p>
            </td>
          </tr>
          <tr>
            <td style="background-color: ${tokens.BADGE_BG}; padding: 12px 24px; text-align: center; border-bottom: 1px solid rgba(0,0,0,0.05);">
              <span style="color: ${tokens.BADGE_TEXT}; font-size: 14px; font-weight: 700;">
                பொறுப்பு / Role: ${tokens.ROLE_LABEL_TA} (${tokens.ROLE_LABEL_EN})
              </span>
            </td>
          </tr>
          <tr>
            <td style="padding: 36px 32px; color: #2D3748; line-height: 1.6;">
              <h2 style="margin: 0 0 12px 0; color: #1A202C; font-size: 20px;">வணக்கம்! புதிய உறுப்பினர் பதிவு</h2>
              <p style="margin: 0 0 16px 0; font-size: 15px; color: #4A5568;">
                சமூக ஊடக ஒருங்கிணைப்பு மற்றும் பணி மேலாண்மை தளத்தில் தங்களை வரவேற்கிறோம். தங்களின் கணக்கை உறுதிசெய்ய கீழ்வரும் 6-இலக்க ஒருமுறை கடவுச்சொல்லைப் பயன்படுத்தவும்:
              </p>
              <p style="margin: 0 0 24px 0; font-size: 13px; color: #718096; font-style: italic;">
                Welcome! Please use the 6-digit verification code below to complete your registration as <strong>${tokens.ROLE_LABEL_EN}</strong>:
              </p>
              <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin: 20px 0;">
                <tr>
                  <td align="center">
                    <div style="background-color: #F7FAFC; border: 2px dashed ${tokens.PRIMARY_COLOR}; border-radius: 10px; padding: 18px 28px; display: inline-block;">
                      <span style="font-family: 'Courier New', monospace; font-size: 38px; font-weight: 800; letter-spacing: 8px; color: ${tokens.PRIMARY_COLOR};">
                        ${tokens.OTP_CODE}
                      </span>
                    </div>
                  </td>
                </tr>
              </table>
              <div style="background-color: #EDF2F7; border-radius: 8px; padding: 14px; margin-top: 20px;">
                <p style="margin: 0 0 4px 0; font-size: 13px; font-weight: 600; color: #2D3748;">
                  &bull; காலாவதி கால அளவு / Expiry: <strong>10 நிமிடங்கள் (10 minutes)</strong>
                </p>
                <p style="margin: 0; font-size: 12px; color: #718096;">
                  இந்த OTP 10 நிமிடங்களுக்கு மட்டுமே செல்லுபடியாகும். (அதிகபட்சம் 5 முறை முயற்சிகள்).
                </p>
              </div>
              <p style="margin: 24px 0 0 0; font-size: 12px; color: #A0AEC0; text-align: center;">
                இதை நீங்கள் கோரவில்லை என்றால், இந்த மின்னஞ்சலைப் புறக்கணிக்கவும்.<br>
                <em>If you did not request this verification code, please ignore this email.</em>
              </p>
            </td>
          </tr>
          <tr>
            <td style="background-color: #F8FAFC; padding: 18px 24px; border-top: 1px solid #E2E8F0; text-align: center; color: #A0AEC0; font-size: 12px;">
              Digital Personal Data Protection (DPDP) Compliant &bull; Independent Platform
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

function renderSigninTemplate(tokens: Record<string, string>): string {
  return `<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
</head>
<body style="margin: 0; padding: 20px 0; background-color: #F4F6F9; font-family: 'Helvetica Neue', Helvetica, Arial, sans-serif;">
  <table width="100%" border="0" cellpadding="0" cellspacing="0">
    <tr>
      <td align="center">
        <table width="540" border="0" cellpadding="0" cellspacing="0" style="background-color: #ffffff; border-radius: 12px; overflow: hidden; box-shadow: 0 4px 20px rgba(0,0,0,0.08); border: 1px solid #E2E8F0;">
          <tr>
            <td style="background: linear-gradient(135deg, ${tokens.GRADIENT_START} 0%, ${tokens.GRADIENT_END} 100%); background-color: ${tokens.PRIMARY_COLOR}; padding: 28px 24px; text-align: center;">
              <h1 style="margin: 0; color: #FFFFFF; font-size: 22px; font-weight: 700;">${tokens.PARTY_NAME_TA}</h1>
              <p style="margin: 4px 0 0 0; color: rgba(255,255,255,0.9); font-size: 14px;">${tokens.PARTY_NAME_EN}</p>
            </td>
          </tr>
          <tr>
            <td style="background-color: #FFFBEB; border-bottom: 1px solid #FDE68A; padding: 10px 24px; text-align: center;">
              <span style="color: #92400E; font-size: 13px; font-weight: 600;">
                பாதுகாப்பான உள்நுழைவு &bull; Secure Sign-In Verification
              </span>
            </td>
          </tr>
          <tr>
            <td style="padding: 32px 30px; color: #2D3748; line-height: 1.5;">
              <p style="margin: 0 0 10px 0; font-size: 15px; color: #1A202C; font-weight: 600;">
                தங்களின் கணக்கில் உள்நுழைய கீழ்வரும் சரிபார்ப்புக் குறியீட்டைப் பயன்படுத்தவும்:
              </p>
              <p style="margin: 0 0 20px 0; font-size: 13px; color: #718096;">
                Use the one-time authentication code below to log in:
              </p>
              <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin: 16px 0;">
                <tr>
                  <td align="center">
                    <div style="background-color: #F8FAFC; border: 2px solid ${tokens.PRIMARY_COLOR}; border-radius: 10px; padding: 16px 26px; display: inline-block;">
                      <span style="font-family: 'Courier New', monospace; font-size: 38px; font-weight: 800; letter-spacing: 8px; color: ${tokens.PRIMARY_COLOR};">
                        ${tokens.OTP_CODE}
                      </span>
                    </div>
                  </td>
                </tr>
              </table>
              <div style="margin-top: 20px; padding: 12px 16px; background-color: #F7FAFC; border-radius: 6px; border-left: 4px solid ${tokens.PRIMARY_COLOR};">
                <p style="margin: 0 0 4px 0; font-size: 13px; color: #4A5568;">
                  &bull; <strong>காலாவதி / Expiry:</strong> 10 நிமிடங்கள் (10 minutes)
                </p>
                <p style="margin: 0; font-size: 12px; color: #718096;">
                  இந்தக் குறியீட்டை வேறு யாருடனும் பகிர வேண்டாம். Do not share this OTP.
                </p>
              </div>
              <p style="margin: 24px 0 0 0; font-size: 12px; color: #A0AEC0; text-align: center;">
                இந்த உள்நுழைவு கோரிக்கையை நீங்கள் செய்யவில்லை என்றால், இந்த மின்னஞ்சலைப் புறக்கணிக்கலாம்.<br>
                <em>If you didn't request this sign-in code, ignore this email.</em>
              </p>
            </td>
          </tr>
          <tr>
            <td style="background-color: #F8FAFC; padding: 16px 24px; border-top: 1px solid #E2E8F0; text-align: center; color: #A0AEC0; font-size: 11px;">
              சுயாதீன களப்பணி தளம் &bull; Independent Field Task Management Platform
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

serve(async (req: Request) => {
  // Supabase Auth sends webhook payload
  try {
    const payload = await req.json();
    const { user, email_data } = payload;

    const email = user?.email || payload.email;
    const otp = email_data?.token || payload.otp;
    const flowType = email_data?.email_action_type || payload.type || "signup"; // "signup", "login", "magiclink"
    
    // User metadata or database lookup for party and role
    const partyCode = user?.user_metadata?.party_code || payload.party_code || "TVK";
    const role = user?.user_metadata?.role || payload.role || "member";

    const partyConfig = PARTY_THEMES[partyCode] || PARTY_THEMES["default"];
    const isSignup = (flowType === "signup");

    const roleLabelEn = role === "leader" ? "Team Leader" : "Field Member";
    const roleLabelTa = role === "leader" ? "அணித் தலைவர்" : "கள உறுப்பினர்";

    const tokens = {
      PARTY_NAME_EN: partyConfig.name_en,
      PARTY_NAME_TA: partyConfig.name_ta,
      PRIMARY_COLOR: partyConfig.primary_color,
      SECONDARY_COLOR: partyConfig.secondary_color,
      GRADIENT_START: partyConfig.gradient_start,
      GRADIENT_END: partyConfig.gradient_end,
      ACCENT_COLOR: partyConfig.accent_color,
      BADGE_BG: partyConfig.badge_bg,
      BADGE_TEXT: partyConfig.badge_text,
      ROLE_LABEL_EN: roleLabelEn,
      ROLE_LABEL_TA: roleLabelTa,
      OTP_CODE: otp || "123456"
    };

    const subject = isSignup 
      ? `[${partyConfig.name_ta}] சரிபார்ப்புக் குறியீடு: ${otp}`
      : `[${partyConfig.name_ta}] உள்நுழைவு கடவுச்சொல்: ${otp}`;

    const htmlContent = isSignup ? renderSignupTemplate(tokens) : renderSigninTemplate(tokens);

    // Retrieve credentials from environment secrets only
    const smtpUser = Deno.env.get("SMTP_USER");
    const smtpPass = Deno.env.get("SMTP_APP_PASSWORD");

    if (!smtpUser || !smtpPass) {
      console.warn("SMTP_USER or SMTP_APP_PASSWORD not set in Supabase secrets. Returning mock success for testing.");
      return new Response(JSON.stringify({ success: true, mocked: true }), {
        headers: { "Content-Type": "application/json" },
        status: 200,
      });
    }

    // Dispatch via Gmail SMTP
    const sender = new GmailSmtpSender(smtpUser, smtpPass);
    await sender.send({
      to: email,
      subject: subject,
      html: htmlContent,
      fromName: `${partyConfig.name_ta} - களப்பணி தளம்`,
      fromEmail: smtpUser
    });

    return new Response(JSON.stringify({ success: true }), {
      headers: { "Content-Type": "application/json" },
      status: 200,
    });
  } catch (error: any) {
    console.error("Send Email Hook Error:", error);
    // Generic response to avoid revealing email existence or internal structure
    return new Response(JSON.stringify({ error: "Failed to deliver authentication code" }), {
      headers: { "Content-Type": "application/json" },
      status: 500,
    });
  }
});
