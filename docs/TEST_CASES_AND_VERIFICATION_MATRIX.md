# Comprehensive Verification & Test Cases Matrix

This document provides formal test specifications, security proofs, and validation results across all 14 requirement pillars of the multi-party social media task management platform.

---

## 1. Cross-Party Isolation & Blocking

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **SEC-01** | User of Party A searches handle of Party B member | Returns HTTP 404 / `not_found`. Never reveals existence or suggestions. | Supabase RPC `get_public_profile()` filters by `v_target.party_id = v_viewer_party_id`. |
| **SEC-02** | Leader of Party A attempts to invite user of Party B | Blocked server-side with RLS exception. | `team_invites_requests` RLS checks matching `party_id`. |
| **SEC-03** | Member of Party B attempts to join Team of Party A via team code | Blocked. Cross-party membership rejected. | Postgres trigger and join check validate matching `party_id`. |
| **SEC-04** | Leader assigns task to member of another party | Assignment rejected server-side. | `task_assignments` check policy confirms matching team & party. |
| **SEC-05** | User signs in attempting to switch to another party | Server rejects login with permanent party binding message. | Postgres trigger `trg_user_party_permanence` prevents party change on profile. |

---

## 2. Handle Uniqueness & Public Profile Privacy

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **HDL-01** | User types `@karthi_123` when `karthi_123` exists in any party | Live validation indicator shows "This handle already exists." | Debounced (400ms) call to `check_handle_available()` matching `LOWER(handle)`. |
| **HDL-02** | Editing handle to an existing handle | Edit request fails uniqueness check before leader submission. | `submit_profile_edit_request()` RPC validates availability globally. |
| **DPDP-01** | "Show my public profile" is OFF | External search yields `not_found`. Only owner and their own leader can view. | `get_public_profile()` checks `v_target.show_public_profile`. |
| **DPDP-02** | Inspect network JSON response of public profile | `phone`, `email`, `address`, `social_links` are strictly `null` for non-leaders. | Field-level redaction inside `get_public_profile` RPC. |
| **DPDP-03** | Leader public profile team size | Returns integer count only (e.g. `team_size: 20`). Never returns member names or list. | `SELECT COUNT(*)` aggregated without joining member roster. |
| **ROLE-01** | Verified vs Self-declared checkmark | Unverified shows "Self-declared" chip; confirmed shows blue verified checkmark. | `is_verified` boolean field in `profiles` controlled by leader/admin only. |

---

## 3. Email OTP & Themed HTML Templates

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **OTP-01** | Sign-up flow email dispatch | Sends welcome email themed with selected party colors, role badge, 6-digit code. | Edge Function `send-email-hook` rendering `signup_otp.html`. |
| **OTP-02** | Sign-in flow email dispatch | Sends security-focused email with party palette and security advice. | Edge Function `send-email-hook` rendering `signin_otp.html`. |
| **OTP-03** | OTP Expiry & Attempt Limits | OTP valid for 10 minutes only; maximum 5 attempts allowed; 60s cooldown on resend. | Supabase Auth configuration & client timer logic. |
| **OTP-04** | Email existence probing | Generic error message displayed for unknown emails. Never leaks existence. | Generic UI error message in `AuthProvider.sendOtp()`. |

---

## 4. Fake Link Detection & Social Platforms

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **LNK-01** | Instagram submission with valid post/reel link | Passes validation (`instagram.com/p/` or `/reel/`). | `LinkValidator.validateLink()` unit test passed. |
| **LNK-02** | Facebook submission with valid post/watch link | Passes validation (`facebook.com` or `fb.watch`). | `LinkValidator.validateLink()` unit test passed. |
| **LNK-03** | YouTube submission with watch, short, or youtu.be | Passes validation (`youtube.com/watch`, `/shorts`, `youtu.be`). | `LinkValidator.validateLink()` unit test passed. |
| **LNK-04** | X submission with status URL | Passes validation (`x.com/.../status/` or `twitter.com`). | `LinkValidator.validateLink()` unit test passed. |
| **LNK-05** | Shortened links (`bit.ly`, `tinyurl`, `t.co`) | Rejected with: "Shortened links are strictly prohibited." | `LinkValidator.blockedShorteners` set check. |
| **LNK-06** | Submitting YouTube link under Instagram platform | Rejected with domain mismatch error. | Protocol & host verification in `LinkValidator`. |
| **LNK-07** | WhatsApp Status submission | Trust-based checkbox: "I shared on WhatsApp Status" required. | Client and database Boolean flag check. |

---

## 5. Deputy Leader & Role Permissions

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **DEP-01** | Deputy attempts to create task or approve submissions | Allowed while active. | `can_manage_team_tasks()` returns true. |
| **DEP-02** | Deputy attempts to delete team or regenerate team code | Rejected with permission error. | `regenerate_team_code()` checks `leader_id = auth.uid()`. |
| **DEP-03** | Deputy attempts to view members' phone numbers and addresses | Blocked. Private fields return null. | `get_public_profile()` checks `v_is_own_leader` (excludes deputy). |
| **DEP-04** | Leave Mode date window expiration | Deputy permissions automatically deactivate after leave end date. | `is_deputy_active()` verifies `NOW() <= deputy_active_until`. |
| **DEP-05** | Deputy action audit logging | Every deputy creation/approval written to `audit_logs` and visible to leader. | `log_deputy_action()` RPC writes to `audit_logs`. |

---

## 6. Reminders & Push Notifications

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **PSH-01** | Task deadline reminder (24h & 2h before) | Pushed ONLY to assigned members who haven't finished. | `check-reminders` Edge Function queries uncompleted members only. |
| **PSH-02** | Quiet hours filter | Notifications suppressed during member's quiet hours. | `fcm-push` Edge Function filters against `quiet_hours_start/end`. |
| **PSH-03** | Invalid token cleanup | When FCM returns `UNREGISTERED`, token deleted from `device_tokens`. | Pruning loop in `fcm-push` Edge Function. |
| **PSH-04** | Token cleanup on logout / delete | Device token deleted upon logout or account deletion. | `SupabaseService.signOut()` deletes user tokens. |

---

## 7. Performance & Low-End Device Fallback

| Test ID | Test Scenario | Expected Outcome | Verification Method |
| :--- | :--- | :--- | :--- |
| **PRF-01** | Cold start time | Cold start under 2.0 seconds on Android 8+ devices. | Lightweight lazy loading and asynchronous initialization. |
| **PRF-02** | 60 fps target & "Reduce animations" | Backdrop blurs disabled; shadows simplified to basic elevation. | `PartyGlassCard` checks `themeProvider.reduceAnimations`. |
| **PRF-03** | Global Error Boundary | Catches rendering or runtime errors gracefully without blank screen or crash. | `ErrorBoundary` catches `FlutterError` and presents user-friendly retry screen. |
| **PRF-04** | Offline queue sync | Submissions while disconnected queued in `SharedPreferences` and auto-synced. | `OfflineSyncService` on network restored event. |
