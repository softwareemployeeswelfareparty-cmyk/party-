import 'package:flutter/material.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('ta'));
  }

  bool get isTamil => locale.languageCode == 'ta';

  static const _localizedValues = <String, Map<String, String>>{
    'ta': {
      // General
      'app_name': 'களப்பணி தளம்',
      'independent_disclaimer': 'அறிவிப்பு: இந்த தளம் எந்தவொரு அரசியல் கட்சியின் அதிகாரப்பூர்வ செயலியும் அல்ல. இது சமூக ஊடக பணிகளை ஒருங்கிணைக்கும் சுயாதீன களப்பணி தளமாகும்.',
      'continue_btn': 'தொடர்க',
      'save': 'சேமிக்க',
      'cancel': 'ரத்து செய்',
      'confirm': 'உறுதி செய்',
      'delete': 'நீக்கு',
      'edit': 'திருத்து',
      'undo': 'செயல்தவிர்',
      'loading': 'ஏற்றப்படுகிறது...',
      'error': 'பிழை ஏற்பட்டது',
      'retry': 'மீண்டும் முயற்சி செய்க',
      'search': 'தேடுக',
      'all': 'அனைத்தும்',
      'select_all': 'அனைவரையும் தேர்வு செய்',
      'verified': 'அங்கீகரிக்கப்பட்டது',
      'self_declared': 'சுய அறிவிப்பு',
      
      // Auth & Identity
      'choose_party': 'தங்கள் அரசியல் கட்சியை தேர்வு செய்க',
      'choose_role': 'தங்களின் பொறுப்பை தேர்வு செய்க',
      'role_leader': 'அணித் தலைவர் (Leader)',
      'role_member': 'கள உறுப்பினர் (Member)',
      'enter_email': 'மின்னஞ்சல் முகவரியை உள்ளிடவும்',
      'send_otp': 'சரிபார்ப்புக் குறியீட்டை (OTP) அனுப்புக',
      'otp_sent_to': 'சரிபார்ப்புக் குறியீடு அனுப்பப்பட்ட மின்னஞ்சல்:',
      'enter_6_digit_otp': '6-இலக்க OTP குறியீட்டை உள்ளிடவும்',
      'verify_and_continue': 'சரிபார்த்து தொடர்க',
      'resend_otp': 'மீண்டும் அனுப்புக',
      'resend_in_seconds': 'மீண்டும் அனுப்ப காத்திருக்கவும்: ',
      'handle_label': 'தனித்துவ பயனர் பெயர் (Handle)',
      'handle_hint': 'எ.கா: karthi_123',
      'handle_exists': 'இந்த பயனர் பெயர் ஏற்கனவே உள்ளது.',
      'handle_available': 'இந்த பயனர் பெயர் கிடைக்கிறது!',
      'full_name': 'முழுப் பெயர்',
      'district': 'மாவட்டம்',
      'constituency': 'சட்டமன்ற தொகுதி',
      'ward': 'வார்டு / பகுதி',
      'party_position': 'கட்சி பொறுப்பு / பதவி',
      'phone_optional': 'தொலைபேசி எண் (விருப்பத்தேர்வு)',
      'address': 'முகவரி',
      'consent_leader': 'எனது தனிப்பட்ட விவரங்களை எனது அணித் தலைவர் மட்டுமே பார்க்க அனுமதிக்கிறேன்.',
      'show_public_profile': 'எனது பொது சுயவிவரத்தை காட்டுக',
      'dpdp_consent': 'டிஜிட்டல் தனிநபர் தரவு பாதுகாப்பு (DPDP) விதிகளுக்கு சம்மதிக்கிறேன்.',
      'party_permanent_warning': 'கவனம்: ஒரு மின்னஞ்சல் ஒரு கட்சிக்கு மட்டுமே நிரந்தரமானது. கட்சியை பின்னர் மாற்ற இயலாது.',
      'signin_title': 'கணக்கில் உள்நுழைக',
      'signup_title': 'புதிய உறுப்பினர் பதிவு',
      'no_account': 'கணக்கு இல்லையா? புதிய பதிவு',
      'have_account': 'ஏற்கனவே கணக்கு உள்ளதா? உள்நுழைக',

      // Leader Dashboard
      'dashboard': 'டாஷ்போர்டு',
      'assigned': 'ஒதுக்கப்பட்டவை',
      'done': 'முடிக்கப்பட்டவை',
      'pending': 'நிலுவையில் உள்ளவை',
      'active_tasks': 'நடப்பு பணிகள்',
      'create_task': 'புதிய பணி உருவாக்குக',
      'my_team': 'என் அணி',
      'team_code': 'அணிக் குறியீடு',
      'regenerate_code': 'குறியீட்டை மாற்று',
      'deputy_leader': 'துணைத் தலைவர்',
      'appoint_deputy': 'துணைத் தலைவரை நியமிக்க',
      'leave_mode': 'விடுப்பு காலம் (Leave Mode)',
      'audit_log': 'செயல்பாட்டு பதிவேடு (Audit Log)',
      'inactive_alert': 'செயலற்ற உறுப்பினர் எச்சரிக்கை',
      'bulk_approve': 'மொத்தமாக ஒப்புதல் அளி',
      'reject': 'நிராகரி',
      'rejection_reason': 'நிராகரிப்புக்கான காரணம்',
      'share_portfolio': 'அணி சாதனை சுருக்கத்தை பகிர்',
      
      // Task Creation & Platform
      'task_title': 'பணி / நிகழ்வு பெயர்',
      'deadline': 'கடைசி நேரம் / தேதி',
      'select_platforms': 'சமூக ஊடக தளங்களை தேர்வு செய்க',
      'task_notes': 'குறிப்புகள் / வழிகாட்டுதல்கள்',
      'save_as_template': 'டெம்ப்ளேட்டாக சேமி',
      'use_template': 'டெம்ப்ளேட்டை பயன்படுத்து',
      'reminder_hours': 'நினைவூட்டல் நேரங்கள் (மணிநேரம்)',
      
      // Member Home & Submission
      'member_home': 'முகப்பு',
      'pending_tasks_banner': ' நிலுவைப் பணிகள் உள்ளன',
      'submit_task': 'பணியை சமர்ப்பிக்க',
      'post_link': 'பதிவு இணைப்பு',
      'whatsapp_shared_tick': 'நான் வாட்ஸ்அப் ஸ்டேட்டஸில் பகிர்ந்தேன்',
      'submission_successful': 'பணி வெற்றிகரமாக சமர்ப்பிக்கப்பட்டது!',
      'pending_reapproval': 'மீள்-ஒப்புதலுக்காக நிலுவையில் உள்ளது',
      'points_earned': 'புள்ளிகள்',
      'badges_title': 'சாதனைப் பதக்கங்கள்',
      'weekly_progress': 'வாராந்திர முன்னேற்றம்',
      
      // Public Profile & DPDP
      'public_profile': 'பொது சுயவிவரம்',
      'member_since': 'உறுப்பினர் காலம்',
      'team_size_label': 'அணி உறுப்பினர்கள் எண்ணிக்கை',
      'not_found': 'சுயவிவரம் காணப்படவில்லை',
      'report_user': 'புகாரளி (Report)',
      'block_user': 'தடைசெய் (Block)',
      'data_export': 'எனது தரவை பதிவிறக்கு (Data Export)',
      'delete_account': 'கணக்கை நீக்கு (30 நாள் அவகாசம்)',

      // Settings
      'settings': 'அமைப்புகள்',
      'language': 'மொழி / Language',
      'dark_mode': 'இருண்ட பயன்முறை (Dark Mode)',
      'reduce_animations': 'அனிமேஷன்களைக் குறைக்கவும்',
      'large_text': 'பெரிய எழுத்துரு (Large Text)',
      'quiet_hours': 'அமைதி நேரம் (Quiet Hours)',
      'logout': 'வெளியேறு',
    },
    'en': {
      // General
      'app_name': 'Field Task Platform',
      'independent_disclaimer': 'Disclaimer: This platform is not an official political party app. It is an independent task coordination tool for field workers.',
      'continue_btn': 'Continue',
      'save': 'Save',
      'cancel': 'Cancel',
      'confirm': 'Confirm',
      'delete': 'Delete',
      'edit': 'Edit',
      'undo': 'Undo',
      'loading': 'Loading...',
      'error': 'An error occurred',
      'retry': 'Retry',
      'search': 'Search',
      'all': 'All',
      'select_all': 'Select All Members',
      'verified': 'Verified',
      'self_declared': 'Self-declared',

      // Auth & Identity
      'choose_party': 'Choose Political Party',
      'choose_role': 'Choose Your Role',
      'role_leader': 'Team Leader',
      'role_member': 'Field Member',
      'enter_email': 'Enter your email address',
      'send_otp': 'Send Verification Code (OTP)',
      'otp_sent_to': 'Verification code sent to:',
      'enter_6_digit_otp': 'Enter 6-digit OTP code',
      'verify_and_continue': 'Verify & Continue',
      'resend_otp': 'Resend OTP',
      'resend_in_seconds': 'Resend available in: ',
      'handle_label': 'Unique Username (Handle)',
      'handle_hint': 'e.g. karthi_123',
      'handle_exists': 'This handle already exists.',
      'handle_available': 'Handle is available!',
      'full_name': 'Full Name',
      'district': 'District',
      'constituency': 'Constituency',
      'ward': 'Ward / Local Area',
      'party_position': 'Party Designation / Position',
      'phone_optional': 'Phone Number (Optional)',
      'address': 'Address',
      'consent_leader': 'My private details are visible only to my team leader.',
      'show_public_profile': 'Show my public profile',
      'dpdp_consent': 'I agree to Digital Personal Data Protection (DPDP) Act terms.',
      'party_permanent_warning': 'Notice: One email is permanently bound to one party. Party switching is not allowed.',
      'signin_title': 'Sign In to Your Account',
      'signup_title': 'New Member Registration',
      'no_account': 'Don\'t have an account? Sign Up',
      'have_account': 'Already registered? Sign In',

      // Leader Dashboard
      'dashboard': 'Dashboard',
      'assigned': 'Assigned',
      'done': 'Completed',
      'pending': 'Pending',
      'active_tasks': 'Active Tasks',
      'create_task': 'Create New Task',
      'my_team': 'My Team',
      'team_code': 'Team Code',
      'regenerate_code': 'Regenerate Code',
      'deputy_leader': 'Deputy Leader',
      'appoint_deputy': 'Appoint Deputy Leader',
      'leave_mode': 'Leave Mode',
      'audit_log': 'Audit Log',
      'inactive_alert': 'Inactive Members Alert',
      'bulk_approve': 'Bulk Approve',
      'reject': 'Reject',
      'rejection_reason': 'Reason for rejection',
      'share_portfolio': 'Share Team Performance',

      // Task Creation & Platform
      'task_title': 'Task / Event Name',
      'deadline': 'Deadline Date & Time',
      'select_platforms': 'Select Social Platforms',
      'task_notes': 'Notes / Guidelines',
      'save_as_template': 'Save as Template',
      'use_template': 'Use Template',
      'reminder_hours': 'Reminder Timing (Hours)',

      // Member Home & Submission
      'member_home': 'Home',
      'pending_tasks_banner': ' pending tasks remaining',
      'submit_task': 'Submit Task',
      'post_link': 'Post Link',
      'whatsapp_shared_tick': 'I shared on WhatsApp Status',
      'submission_successful': 'Task submitted successfully!',
      'pending_reapproval': 'Pending re-approval',
      'points_earned': 'Points',
      'badges_title': 'Earned Badges',
      'weekly_progress': 'Weekly Progress',

      // Public Profile & DPDP
      'public_profile': 'Public Profile',
      'member_since': 'Member Since',
      'team_size_label': 'Team Members Count',
      'not_found': 'Profile not found',
      'report_user': 'Report User',
      'block_user': 'Block User',
      'data_export': 'Export My Data (DPDP)',
      'delete_account': 'Delete Account (30-day grace)',

      // Settings
      'settings': 'Settings',
      'language': 'Language',
      'dark_mode': 'Dark Mode',
      'reduce_animations': 'Reduce Animations',
      'large_text': 'Large Text',
      'quiet_hours': 'Quiet Hours',
      'logout': 'Sign Out',
    }
  };

  String text(String key) {
    return _localizedValues[locale.languageCode]?[key] ?? 
           _localizedValues['ta']?[key] ?? 
           key;
  }
}

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['ta', 'en'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}
