import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_constants.dart';
import '../models/user_profile_model.dart';

class SupabaseService {
  static SupabaseService? _instance;
  static SupabaseService get instance => _instance ??= SupabaseService._();

  SupabaseService._();

  SupabaseClient get client => Supabase.instance.client;
  User? get currentUser => client.auth.currentUser;
  bool get isAuthenticated => currentUser != null;

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: AppConstants.supabaseUrl,
      anonKey: AppConstants.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  /// Sends 6-digit email OTP for Sign-up or Sign-in
  Future<void> sendEmailOtp({
    required String email,
    required bool isSignUp,
    String? partyCode,
    String? role,
  }) async {
    await client.auth.signInWithOtp(
      email: email.trim().toLowerCase(),
      data: {
        'party_code': partyCode,
        'role': role,
        'is_signup': isSignUp,
      },
      shouldCreateUser: isSignUp,
    );
  }

  /// Verifies 6-digit OTP code
  Future<AuthResponse> verifyEmailOtp({
    required String email,
    required String token,
    required OtpType type,
  }) async {
    return await client.auth.verifyOTP(
      email: email.trim().toLowerCase(),
      token: token.trim(),
      type: type,
    );
  }

  /// Check if handle is globally available (case-insensitive)
  Future<bool> isHandleAvailable(String handle, {String? excludeUserId}) async {
    try {
      final res = await client.rpc(
        'check_handle_available',
        params: {
          'p_handle': handle.trim(),
          'p_exclude_user_id': excludeUserId,
        },
      );
      return res as bool? ?? false;
    } catch (_) {
      // Fallback direct check
      final query = client
          .from('profiles')
          .select('id')
          .ilike('handle', handle.trim());
      final res = await query;
      return (res as List).isEmpty;
    }
  }

  /// Resolve party UUID from party code (e.g. 'TVK' -> UUID)
  Future<String?> getPartyUuidByCode(String code) async {
    try {
      final data = await client
          .from('parties')
          .select('id')
          .eq('code', code.trim().toUpperCase())
          .maybeSingle();
      return data?['id'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Fetch user profile with party code
  Future<UserProfile?> getUserProfile(String userId) async {
    try {
      final data = await client
          .from('profiles')
          .select('*, parties(code)')
          .eq('id', userId)
          .maybeSingle();
      if (data == null) return null;
      return UserProfile.fromJson(data);
    } catch (e) {
      return null;
    }
  }

  /// Fetch public profile with strict same-party isolation
  Future<Map<String, dynamic>?> getPublicProfile(String handle) async {
    try {
      final res = await client.rpc(
        'get_public_profile',
        params: {'p_handle': handle.trim()},
      );
      if (res is Map && res['error'] == 'not_found') {
        return null;
      }
      return Map<String, dynamic>.from(res as Map);
    } catch (e) {
      return null;
    }
  }

  /// Register or update FCM device token
  Future<void> syncDeviceToken(String token) async {
    if (currentUser == null) return;
    try {
      await client.from('device_tokens').upsert({
        'user_id': currentUser!.id,
        'token': token,
        'platform': 'android',
        'last_seen': DateTime.now().toIso8601String(),
      }, onConflict: 'token');
    } catch (_) {
      // Ignore background sync errors
    }
  }

  /// Sign out
  Future<void> signOut() async {
    if (currentUser != null) {
      // Clean up device token on logout
      try {
        await client
            .from('device_tokens')
            .delete()
            .eq('user_id', currentUser!.id);
      } catch (_) {}
    }
    await client.auth.signOut();
  }
}
