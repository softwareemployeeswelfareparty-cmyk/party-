import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/models/team_model.dart';
import '../../core/services/supabase_service.dart';

class TeamProvider extends ChangeNotifier {
  final SupabaseService _supabase = SupabaseService.instance;

  TeamModel? _team;
  List<TeamMemberModel> _members = [];
  List<TeamMemberModel> _inactiveMembers = [];
  List<Map<String, dynamic>> _editRequests = [];
  List<Map<String, dynamic>> _incomingRequests = [];
  List<Map<String, dynamic>> _outgoingRequests = [];
  Map<String, dynamic>? _memberCurrentTeam;
  bool _isLoading = false;
  String? _errorMessage;

  TeamModel? get team => _team;
  List<TeamMemberModel> get members => _members;
  List<TeamMemberModel> get inactiveMembers => _inactiveMembers;
  List<Map<String, dynamic>> get editRequests => _editRequests;
  List<Map<String, dynamic>> get incomingRequests => _incomingRequests;
  List<Map<String, dynamic>> get outgoingRequests => _outgoingRequests;
  Map<String, dynamic>? get memberCurrentTeam => _memberCurrentTeam;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String _extractPgError(Object e) {
    if (e is PostgrestException) {
      return e.message;
    }
    return e.toString();
  }

  /// Auto-create (if needed) and load the Leader's/Deputy's real team
  Future<String?> ensureAndLoadLeaderTeam() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await _supabase.client.rpc('ensure_leader_team');
      if (res is Map<String, dynamic>) {
        _team = TeamModel.fromJson(res);
      } else if (res is Map) {
        _team = TeamModel.fromJson(Map<String, dynamic>.from(res));
      }

      if (_team != null) {
        await loadTeamData(_team!.id);
        await fetchInvitesAndRequests();
        return _team!.id;
      }
      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'அணி விவரங்களை ஏற்றுவதில் பிழை: ${_extractPgError(e)}';
      notifyListeners();
      return null;
    }
  }

  /// Load team details and dashboard data
  Future<void> loadTeamData(String teamId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // 1. Fetch team
      final teamRes = await _supabase.client
          .from('teams')
          .select()
          .eq('id', teamId)
          .single();
      _team = TeamModel.fromJson(teamRes);

      // 2. Fetch stats & members via RPC
      final statsRes = await _supabase.client.rpc(
        'get_leader_dashboard_stats',
        params: {'p_team_id': teamId},
      );

      if (statsRes is Map) {
        if (statsRes['members'] != null) {
          final memList = statsRes['members'] as List;
          _members = memList.map((m) => TeamMemberModel.fromJson(m)).toList();
        }
        if (statsRes['inactive_alerts'] != null) {
          final inactList = statsRes['inactive_alerts'] as List;
          _inactiveMembers = inactList.map((m) => TeamMemberModel.fromJson(m)).toList();
        }
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'அணி விவரங்களை ஏற்றுவதில் பிழை: $e';
      notifyListeners();
    }
  }

  /// Regenerate team code (Old one stops working immediately)
  Future<String?> regenerateTeamCode() async {
    if (_team == null) return null;

    try {
      final newCode = await _supabase.client.rpc(
        'regenerate_team_code',
        params: {'p_team_id': _team!.id},
      );

      _team = TeamModel(
        id: _team!.id,
        partyId: _team!.partyId,
        leaderId: _team!.leaderId,
        teamName: _team!.teamName,
        teamCode: newCode.toString(),
        deputyId: _team!.deputyId,
        deputyActiveFrom: _team!.deputyActiveFrom,
        deputyActiveUntil: _team!.deputyActiveUntil,
        leaderboardVisibleToMembers: _team!.leaderboardVisibleToMembers,
        createdAt: _team!.createdAt,
      );
      notifyListeners();
      return newCode.toString();
    } catch (e) {
      _errorMessage = 'குறியீட்டை மாற்றுவதில் பிழை: $e';
      notifyListeners();
      return null;
    }
  }

  /// Appoint or remove Deputy Leader with optional Leave Mode date range
  Future<bool> setDeputyLeader({
    required String? deputyUserId,
    DateTime? leaveModeStart,
    DateTime? leaveModeEnd,
  }) async {
    if (_team == null) return false;

    try {
      await _supabase.client.from('teams').update({
        'deputy_id': deputyUserId,
        'deputy_active_from': leaveModeStart?.toIso8601String(),
        'deputy_active_until': leaveModeEnd?.toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', _team!.id);

      // Log deputy appointment to audit log
      await _supabase.client.rpc('log_deputy_action', params: {
        'p_team_id': _team!.id,
        'p_action': deputyUserId != null ? 'appoint_deputy' : 'remove_deputy',
        'p_target_type': 'profile',
        'p_target_id': deputyUserId,
        'p_details': {
          'leave_mode_start': leaveModeStart?.toIso8601String(),
          'leave_mode_end': leaveModeEnd?.toIso8601String(),
        },
      });

      _team = TeamModel(
        id: _team!.id,
        partyId: _team!.partyId,
        leaderId: _team!.leaderId,
        teamName: _team!.teamName,
        teamCode: _team!.teamCode,
        deputyId: deputyUserId,
        deputyActiveFrom: leaveModeStart,
        deputyActiveUntil: leaveModeEnd,
        leaderboardVisibleToMembers: _team!.leaderboardVisibleToMembers,
        createdAt: _team!.createdAt,
      );
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'துணைத் தலைவர் நியமனத்தில் பிழை: $e';
      notifyListeners();
      return false;
    }
  }

  /// Remove or mark member inactive
  Future<void> updateMemberStatus(String memberId, String newStatus) async {
    if (_team == null) return;

    await _supabase.client.from('team_members').update({
      'status': newStatus,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('team_id', _team!.id).eq('member_id', memberId);

    _members.removeWhere((m) => m.memberId == memberId);
    notifyListeners();
  }

  /// Fetch sensitive edit requests for Leader review
  Future<void> fetchEditRequests() async {
    if (_team == null) return;

    try {
      final res = await _supabase.client
          .from('profile_edit_requests')
          .select('''
            *,
            profiles:user_id(full_name, handle)
          ''')
          .eq('team_id', _team!.id)
          .eq('status', 'pending')
          .order('created_at', ascending: false);

      _editRequests = List<Map<String, dynamic>>.from(res as List);
      notifyListeners();
    } catch (_) {}
  }

  /// Approve or reject sensitive profile edit request
  Future<void> reviewEditRequest(String requestId, bool approve, {String? rejectionReason}) async {
    try {
      await _supabase.client.rpc('review_profile_edit_request', params: {
        'p_request_id': requestId,
        'p_status': approve ? 'approved' : 'rejected',
        'p_rejection_reason': rejectionReason,
      });

      _editRequests.removeWhere((r) => r['id'] == requestId);
      notifyListeners();
    } catch (e) {
      _errorMessage = 'கோரிக்கையை மதிப்பாய்வு செய்வதில் பிழை: ${_extractPgError(e)}';
      notifyListeners();
    }
  }

  /// Load incoming & outgoing invites/join requests for current user
  Future<void> fetchInvitesAndRequests() async {
    try {
      final res = await _supabase.client.rpc('get_my_team_invites_requests');
      if (res is Map) {
        final inc = res['incoming'] as List? ?? [];
        final out = res['outgoing'] as List? ?? [];
        _incomingRequests = inc.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _outgoingRequests = out.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Load member's current active team + pending invites/requests
  Future<void> loadMemberTeamState() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final teamRes = await _supabase.client.rpc('get_member_current_team');
      if (teamRes is Map) {
        _memberCurrentTeam = Map<String, dynamic>.from(teamRes);
      } else {
        _memberCurrentTeam = null;
      }
      await fetchInvitesAndRequests();
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'அணி நிலையை ஏற்றுவதில் பிழை: ${_extractPgError(e)}';
      notifyListeners();
    }
  }

  /// Leader invites a member by @handle (Same party only, creates pending invite)
  Future<bool> sendTeamInvite(String targetHandle) async {
    _errorMessage = null;
    try {
      if (_team == null) {
        await ensureAndLoadLeaderTeam();
      }
      if (_team == null) {
        _errorMessage = 'உங்கள் அணி இன்னும் உருவாக்கப்படவில்லை.';
        notifyListeners();
        return false;
      }

      await _supabase.client.rpc('send_team_invite', params: {
        'p_team_id': _team!.id,
        'p_target_handle': targetHandle.trim().replaceAll('@', ''),
      });

      await fetchInvitesAndRequests();
      return true;
    } catch (e) {
      _errorMessage = _extractPgError(e);
      notifyListeners();
      return false;
    }
  }

  /// Member requests to join a leader's team via @handle or Team Code
  Future<bool> requestJoinTeam(String handleOrCode) async {
    _errorMessage = null;
    try {
      await _supabase.client.rpc('request_join_team', params: {
        'p_target': handleOrCode.trim(),
      });
      await fetchInvitesAndRequests();
      return true;
    } catch (e) {
      _errorMessage = _extractPgError(e);
      notifyListeners();
      return false;
    }
  }

  /// Accept, Reject, or Cancel a pending team invite/request
  Future<bool> respondToInviteOrRequest({
    required String requestId,
    required String action, // 'accepted', 'rejected', 'cancelled'
    bool isLeader = false,
  }) async {
    _errorMessage = null;
    try {
      await _supabase.client.rpc('respond_team_invite_request', params: {
        'p_request_id': requestId,
        'p_action': action,
      });

      if (isLeader && _team != null) {
        await loadTeamData(_team!.id);
      } else {
        await loadMemberTeamState();
      }
      await fetchInvitesAndRequests();
      return true;
    } catch (e) {
      _errorMessage = _extractPgError(e);
      notifyListeners();
      return false;
    }
  }

  /// Member leaves their current team anytime
  Future<bool> leaveCurrentTeam() async {
    final user = _supabase.currentUser;
    if (user == null || _memberCurrentTeam == null) return false;
    _errorMessage = null;
    try {
      await _supabase.client
          .from('team_members')
          .delete()
          .eq('team_id', _memberCurrentTeam!['team_id'])
          .eq('member_id', user.id);

      _memberCurrentTeam = null;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'அணியிலிருந்து வெளியேறுவதில் பிழை: ${_extractPgError(e)}';
      notifyListeners();
      return false;
    }
  }
}
