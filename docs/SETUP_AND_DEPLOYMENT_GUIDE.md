# Setup, Secrets, and Deployment Guide

## 1. Overview
This guide provides complete instructions for deploying the political party social media task management platform, configuring environment secrets in Supabase, and deploying the Edge Functions.

---

## 2. Gmail SMTP & Google App Password Setup
To enable sending branded OTP verification emails through Gmail:
1. Navigate to your Google Account: [https://myaccount.google.com/security](https://myaccount.google.com/security)
2. Ensure **2-Step Verification** is enabled for your account.
3. Under 2-Step Verification, scroll down to **App passwords**.
4. Enter an App name: `PartyTask Mailer` and click **Create**.
5. Copy the 16-character generated password (e.g. `abcd efgh ijkl mnop`).
6. Set the Supabase Secrets using the Supabase CLI or dashboard:
   ```bash
   supabase secrets set SMTP_USER="your-email@gmail.com"
   supabase secrets set SMTP_APP_PASSWORD="abcdefghijklmnop"
   ```

---

## 3. Firebase Cloud Messaging (FCM HTTP v1) Setup
To enable high-priority push notifications for tasks, reminders, and announcements:
1. Go to the [Firebase Console](https://console.firebase.google.com/).
2. Create or select your project (e.g. `tvk-task-tracker`).
3. Click the gear icon next to Project Overview &rarr; **Project settings**.
4. Go to the **Service accounts** tab.
5. Under Firebase Admin SDK, click **Generate new private key**.
6. A JSON file will download. Copy the entire file contents as a single-line string.
7. Set the Supabase Secret:
   ```bash
   supabase secrets set FCM_SERVICE_ACCOUNT='{"type":"service_account","project_id":"...","private_key":"..."}'
   ```
8. In the Firebase Console &rarr; Cloud Messaging:
   - Ensure the **Firebase Cloud Messaging API (V1)** is enabled in Google Cloud Console.

---

## 4. Supabase Database & Edge Functions Deployment

### 4.1 Apply Database Migrations
Run the migrations in order:
```bash
supabase db push
# Or execute the SQL files in the Supabase SQL Editor:
# 1. supabase/migrations/20261129000001_init_schema.sql
# 2. supabase/migrations/20261129000002_cron_and_rpcs.sql
```

### 4.2 Configure Supabase Auth Send Email Hook
1. Go to **Supabase Dashboard** &rarr; **Authentication** &rarr; **Hooks**.
2. Under **Send Email Hook**, enable the hook.
3. Select **Edge Function** and set the endpoint to `send-email-hook`.
4. Save changes. Now Supabase Auth automatically invokes our Edge Function for OTP emails.

### 4.3 Deploy Edge Functions
Deploy all functions to Supabase:
```bash
supabase functions deploy send-email-hook --no-verify-jwt
supabase functions deploy fcm-push
supabase functions deploy check-reminders
```

### 4.4 Set Up pg_cron for Automated Task Reminders
Run this SQL script in the Supabase SQL Editor:
```sql
-- Schedule task reminders check every 15 minutes
SELECT cron.schedule(
    'check-task-reminders',
    '*/15 * * * *',
    $$
    SELECT
      net.http_post(
          url:='https://imzuojfpatoewqxnfspb.supabase.co/functions/v1/check-reminders',
          headers:='{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.settings.service_role_key', true) || '"}'::jsonb
      ) as request_id;
    $$
);
```

---

## 5. Security & DPDP Compliance Verification
- **One Email = One Party:** Enforced server-side via database trigger `trg_user_party_permanence`.
- **Public Profile Privacy:** Returns 404 for different parties or if `show_public_profile` is false.
- **Sensitive Fields Redaction:** Phone, email, address, and social links are strictly hidden from everyone except the member's direct leader.
- **Leader Team Size:** Displayed as a count only (`"20 members"`), member lists are never leaked.
- **Fake Link Detector:** Domain regex enforces `instagram.com`, `facebook.com`, `youtube.com`, `x.com`.
