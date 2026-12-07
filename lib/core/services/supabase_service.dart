import 'package:supabase_flutter/supabase_flutter.dart';
import '../constants/app_constants.dart';
import '../models/user_profile_model.dart';

enum ProfileLoadStatus { ok, notFound, revoked, error }

class ProfileFetchResult {
  final ProfileLoadStatus status;
  final UserProfile? profile;
  final String? errorMessage;

  const ProfileFetchResult({
    required this.status,
    this.profile,
    this.errorMessage,
  });
}

class SupabaseService {
  static SupabaseService? _instance;
  static SupabaseService get instance => _instance ??= SupabaseService._();

  SupabaseService._();

  SupabaseClient get client => Supabase.instance.client;
  User? get currentUser => client.auth.currentUser;
  bool get isAuthenticated => currentUser != null;

  /// Retries transient mobile socket/TLS drops (e.g. "Connection reset by peer") cleanly.
  static Future<T> withRetry<T>(Future<T> Function() fn, {int maxAttempts = 3}) async {
    Object? lastError;
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        return await fn();
      } catch (e) {
        lastError = e;
        final msg = e.toString().toLowerCase();
        final isTransient = msg.contains('connection reset') ||
            msg.contains('socketexception') ||
            msg.contains('clientexception') ||
            msg.contains('connection closed') ||
            msg.contains('timed out');
        if (!isTransient || attempt == maxAttempts) {
          rethrow;
        }
        await Future.delayed(Duration(milliseconds: 300 * attempt));
      }
    }
    throw lastError ?? StateError('withRetry failed');
  }

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: AppConstants.supabaseUrl,
      anonKey: AppConstants.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  /// Sends email OTP for Sign-up or Sign-in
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

  /// Verifies OTP code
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
          'p_handle': handle.trim().replaceAll('@', ''),
          'p_exclude_user_id': excludeUserId,
        },
      );
      return res as bool? ?? false;
    } catch (_) {
      final query = client
          .from('profiles')
          .select('id')
          .ilike('handle', handle.trim().replaceAll('@', ''));
      final res = await query;
      return (res as List).isEmpty;
    }
  }

  /// Rename current user's handle atomically at DB level
  Future<String> renameHandle(String newHandle) async {
    final res = await client.rpc(
      'rename_my_handle',
      params: {'p_new_handle': newHandle.trim().replaceAll('@', '')},
    );
    return res.toString();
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

  /// Fetch user profile with status discrimination (avoids showing Create Handle on network error)
  /// Includes RPC & plain-select fallbacks to avoid RLS join/recursion blockers.
  Future<ProfileFetchResult> fetchUserProfileWithStatus(String userId) async {
    Object? primaryError;
    try {
      final data = await withRetry(() => client
          .from('profiles')
          .select('*, parties(code)')
          .eq('id', userId)
          .maybeSingle());
      if (data == null) {
        return const ProfileFetchResult(status: ProfileLoadStatus.notFound);
      }
      final profile = UserProfile.fromJson(data);
      if (!profile.isAccountActive) {
        return ProfileFetchResult(status: ProfileLoadStatus.revoked, profile: profile);
      }
      return ProfileFetchResult(status: ProfileLoadStatus.ok, profile: profile);
    } catch (e) {
      primaryError = e;
    }

    // Fallback 1: SECURITY DEFINER get_my_profile() RPC (bypasses any RLS recursion or join error)
    try {
      final rpcRes = await client.rpc('get_my_profile');
      if (rpcRes == null) {
        return const ProfileFetchResult(status: ProfileLoadStatus.notFound);
      }
      if (rpcRes is Map) {
        final profile = UserProfile.fromJson(Map<String, dynamic>.from(rpcRes));
        if (!profile.isAccountActive) {
          return ProfileFetchResult(status: ProfileLoadStatus.revoked, profile: profile);
        }
        return ProfileFetchResult(status: ProfileLoadStatus.ok, profile: profile);
      }
    } catch (_) {}

    // Fallback 2: Plain select without parties relation join
    try {
      final plainData = await client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (plainData == null) {
        return const ProfileFetchResult(status: ProfileLoadStatus.notFound);
      }
      final profile = UserProfile.fromJson(plainData);
      if (!profile.isAccountActive) {
        return ProfileFetchResult(status: ProfileLoadStatus.revoked, profile: profile);
      }
      return ProfileFetchResult(status: ProfileLoadStatus.ok, profile: profile);
    } catch (e2) {
      final errObj = primaryError;
      final details = errObj is PostgrestException
          ? '${errObj.code ?? 'DB'}: ${errObj.message}'
          : '${errObj.toString()} | $e2';
      return ProfileFetchResult(
        status: ProfileLoadStatus.error,
        errorMessage: details,
      );
    }
  }

  /// Fetch user profile (convenience wrapper)
  Future<UserProfile?> getUserProfile(String userId) async {
    final res = await fetchUserProfileWithStatus(userId);
    return res.status == ProfileLoadStatus.ok ? res.profile : null;
  }

  /// Resolve task securely via opaque share token (Phase 5)
  Future<Map<String, dynamic>> resolveTaskByShareToken(String token) async {
    final res = await client.rpc(
      'resolve_task_by_share_token',
      params: {'p_token': token.trim()},
    );
    if (res is Map) {
      return Map<String, dynamic>.from(res);
    }
    return {'authorized': false, 'reason': 'access_denied'};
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

  /// Invoke server-side Permanent Account Deletion Edge Function (Phase 10)
  Future<Map<String, dynamic>> permanentlyDeleteAccount({
    required String confirmText,
    String? transferToUserId,
  }) async {
    final res = await client.functions.invoke(
      'delete-account',
      body: {
        'confirmText': confirmText.trim(),
        if (transferToUserId != null && transferToUserId.isNotEmpty)
          'transferToUserId': transferToUserId,
      },
    );

    if (res.data is Map) {
      return Map<String, dynamic>.from(res.data as Map);
    }
    return {
      'success': res.status == 200,
      'status': res.status == 200 ? 'completed' : 'failed',
      'error': 'Unexpected server response (${res.status})',
    };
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
