import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/models/user_profile_model.dart';
import '../../core/services/supabase_service.dart';

enum HandleStatus { idle, checking, available, taken, invalid }

class AuthProvider extends ChangeNotifier {
  final SupabaseService _supabase = SupabaseService.instance;

  UserProfile? _userProfile;
  bool _isLoading = false;
  String? _errorMessage;

  // Selected sign-up context
  String? _selectedPartyCode;
  String? _selectedPartyId;
  String _selectedRole = 'member'; // 'leader' or 'member'

  // OTP State
  String? _pendingEmail;
  bool _isSignUpFlow = true;
  int _resendCooldownSeconds = 0;
  Timer? _cooldownTimer;

  // Handle Live Checking
  HandleStatus _handleStatus = HandleStatus.idle;
  Timer? _handleDebounceTimer;

  UserProfile? get userProfile => _userProfile;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get selectedPartyCode => _selectedPartyCode;
  String? get selectedPartyId => _selectedPartyId;
  String get selectedRole => _selectedRole;
  String? get pendingEmail => _pendingEmail;
  bool get isSignUpFlow => _isSignUpFlow;
  int get resendCooldownSeconds => _resendCooldownSeconds;
  bool get canResendOtp => _resendCooldownSeconds == 0;
  HandleStatus get handleStatus => _handleStatus;
  bool get isAuthenticated => _supabase.isAuthenticated;

  void setSelectedParty(String code, String id, {bool notify = true}) {
    _selectedPartyCode = code;
    _selectedPartyId = id;
    if (notify) notifyListeners();
  }

  void clearError({bool notify = true}) {
    _errorMessage = null;
    if (notify) notifyListeners();
  }

  void setSelectedRole(String role) {
    _selectedRole = role;
    notifyListeners();
  }

  /// Live handle checking as the user types (with 400ms debounce)
  void checkHandleLive(String handle) {
    _handleDebounceTimer?.cancel();
    final trimmed = handle.trim().replaceAll('@', '');

    if (trimmed.isEmpty || trimmed.length < 3) {
      _handleStatus = HandleStatus.invalid;
      notifyListeners();
      return;
    }

    // Must be alphanumeric + underscores only
    final validChars = RegExp(r'^[a-zA-Z0-9_]+$');
    if (!validChars.hasMatch(trimmed)) {
      _handleStatus = HandleStatus.invalid;
      notifyListeners();
      return;
    }

    _handleStatus = HandleStatus.checking;
    notifyListeners();

    _handleDebounceTimer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final isAvailable = await _supabase.isHandleAvailable(trimmed, excludeUserId: _userProfile?.id);
        _handleStatus = isAvailable ? HandleStatus.available : HandleStatus.taken;
      } catch (_) {
        _handleStatus = HandleStatus.idle;
      }
      notifyListeners();
    });
  }

  /// Send Email OTP (Sign-up or Sign-in)
  Future<bool> sendOtp({required String email, required bool isSignUp}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _pendingEmail = email.trim().toLowerCase();
      _isSignUpFlow = isSignUp;

      await _supabase.sendEmailOtp(
        email: _pendingEmail!,
        isSignUp: isSignUp,
        partyCode: _selectedPartyCode,
        role: _selectedRole,
      );

      _startResendCooldown();
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      final errStr = e.toString().toLowerCase();
      debugPrint('Auth sendOtp error: $e');

      if (errStr.contains('signups not allowed') || 
          errStr.contains('user not found') || 
          errStr.contains('signup')) {
        _errorMessage = 'இந்த மின்னஞ்சல் இன்னும் பதிவு செய்யப்படவில்லை. தயவுசெய்து கீழே உள்ள "புதிய பதிவு" (Sign Up) என்பதைத் தேர்வு செய்யவும்.';
      } else if (errStr.contains('rate limit') || errStr.contains('too many requests')) {
        _errorMessage = 'அதிக முறை கோரிக்கை விடுக்கப்பட்டது. தயவுசெய்து சிறிது நேரம் (60 வினாடிகள்) கழித்து முயற்சிக்கவும்.';
      } else if (e is AuthException) {
        _errorMessage = 'மின்னஞ்சல் பிழை: ${e.message}';
      } else {
        _errorMessage = 'சரிபார்ப்புக் குறியீடு அனுப்புவதில் பிழை: $e';
      }
      notifyListeners();
      return false;
    }
  }

  void _startResendCooldown() {
    _resendCooldownSeconds = 60;
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCooldownSeconds > 0) {
        _resendCooldownSeconds--;
        notifyListeners();
      } else {
        timer.cancel();
      }
    });
  }

  /// Verify 6-digit OTP code
  Future<bool> verifyOtp(String otpCode) async {
    if (_pendingEmail == null) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      AuthResponse res;
      final primaryType = _isSignUpFlow ? OtpType.signup : OtpType.email;
      final fallbackType = _isSignUpFlow ? OtpType.email : OtpType.signup;
      try {
        res = await _supabase.verifyEmailOtp(
          email: _pendingEmail!,
          token: otpCode.trim(),
          type: primaryType,
        );
      } catch (firstErr) {
        // Fallback if Supabase issued a magiclink/email token during signup or vice versa
        res = await _supabase.verifyEmailOtp(
          email: _pendingEmail!,
          token: otpCode.trim(),
          type: fallbackType,
        );
      }

      if (res.user != null) {
        // Fetch or load profile
        await loadCurrentUserProfile();

        // If sign-in flow: verify party matches only if a party was explicitly chosen
        if (!_isSignUpFlow && _userProfile != null && _selectedPartyCode != null) {
          final loadedCode = _userProfile!.partyCode;
          if (loadedCode != null && loadedCode.toUpperCase() != _selectedPartyCode!.toUpperCase()) {
            await _supabase.signOut();
            _errorMessage = 'இந்தக் கணக்கு வேறு ஒரு கட்சிக்கு பதிவு செய்யப்பட்டுள்ளது. கட்சியை மாற்ற இயலாது.';
            _isLoading = false;
            notifyListeners();
            return false;
          }
        }

        _isLoading = false;
        notifyListeners();
        return true;
      }

      _errorMessage = 'தவறான OTP குறியீடு அல்லது காலாவதியானது.';
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'OTP சரிபார்ப்பில் பிழை ஏற்பட்டது. மீண்டும் முயற்சிக்கவும்.';
      notifyListeners();
      return false;
    }
  }

  /// Complete Sign-up Profile Creation
  Future<bool> completeProfile({
    required String handle,
    required String fullName,
    String? photoUrl,
    required String district,
    required String constituency,
    required String ward,
    required String partyPosition,
    String? phone,
    String? address,
    Map<String, dynamic> socialLinks = const {},
    required bool consentLeaderView,
    required bool showPublicProfile,
  }) async {
    final user = _supabase.currentUser;
    final partyCode = _selectedPartyCode ?? _selectedPartyId;
    if (user == null || partyCode == null) {
      _errorMessage = 'உறுப்பினர் அமர்வு அல்லது கட்சி தகவல் இல்லை. மீண்டும் முயற்சிக்கவும்.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Resolve real UUID from public.parties table
      final partyUuid = await _supabase.getPartyUuidByCode(partyCode);
      if (partyUuid == null) {
        _isLoading = false;
        _errorMessage = 'தேர்ந்தெடுக்கப்பட்ட கட்சி ($partyCode) தரவுத்தளத்தில் காணப்படவில்லை. SQL அமைப்பைச் சரிபார்க்கவும்.';
        notifyListeners();
        return false;
      }

      final profile = UserProfile(
        id: user.id,
        partyId: partyUuid,
        partyCode: partyCode.toUpperCase(),
        role: _selectedRole,
        handle: handle.trim().replaceAll('@', ''),
        fullName: fullName.trim(),
        photoUrl: photoUrl,
        district: district.trim(),
        constituency: constituency.trim(),
        ward: ward.trim(),
        partyPosition: partyPosition.trim(),
        phone: phone?.trim(),
        address: address?.trim(),
        socialLinks: socialLinks,
        consentLeaderView: consentLeaderView,
        showPublicProfile: showPublicProfile,
        isVerified: false, // Starts as Self-declared until verified
        createdAt: DateTime.now(),
      );

      await _supabase.client.from('profiles').upsert(profile.toJson());
      _userProfile = profile;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'சுயவிவரம் உருவாக்குவதில் பிழை ஏற்பட்டது: $e';
      notifyListeners();
      return false;
    }
  }

  /// Load current user profile from Supabase
  Future<void> loadCurrentUserProfile() async {
    final user = _supabase.currentUser;
    if (user == null) {
      _userProfile = null;
      notifyListeners();
      return;
    }

    try {
      _userProfile = await _supabase.getUserProfile(user.id);
      notifyListeners();
    } catch (_) {}
  }

  /// Sign out
  Future<void> signOut() async {
    await _supabase.signOut();
    _userProfile = null;
    _selectedPartyCode = null;
    _selectedPartyId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _handleDebounceTimer?.cancel();
    super.dispose();
  }
}
