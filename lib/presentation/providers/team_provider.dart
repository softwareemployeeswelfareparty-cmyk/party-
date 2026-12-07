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
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _connectionHistory = [];
  List<Map<String, dynamic>> _notifications = [];
  Map<String, dynamic> _historyStats = {'total_events': 0, 'accepted_count': 0, 'pending_count': 0};
  Map<String, dynamic>? _memberCurrentTeam;
  RealtimeChannel? _teamRealtimeChannel;
  bool _isLoading = false;
  String? _errorMessage;

  TeamModel? get team => _team;
  List<TeamMemberModel> get members => _members;
  List<TeamMemberModel> get inactiveMembers => _inactiveMembers;
  List<Map<String, dynamic>> get editRequests => _editRequests;
  List<Map<String, dynamic>> get incomingRequests => _incomingRequests;
  List<Map<String, dynamic>> get outgoingRequests => _outgoingRequests;
  List<Map<String, dynamic>> get groups => _groups;
  List<Map<String, dynamic>> get connectionHistory => _connectionHistory;
  List<Map<String, dynamic>> get notifications => _notifications;
  int get unreadNotificationCount => _notifications.where((n) => n['is_read'] != true).length;
  Map<String, dynamic> get historyStats => _historyStats;
  Map<String, dynamic>? get memberCurrentTeam => _memberCurrentTeam;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  String _extractPgError(Object e) {
    if (e is PostgrestException) {
      return e.message;
    }
    final s = e.toString();
    if (s.contains('Connection reset') || s.contains('SocketException') || s.contains('ClientException')) {
      return 'இணைய இணைப்பு தற்காலிகமாகத் துண்டிக்கப்பட்டது. ↻ அழுத்தி மீண்டும் முயற்சிக்கவும்.';
    }
    return s;
  }

  /// Auto-create (if needed) and load the Leader's/Deputy's real team
  Future<String?> ensureAndLoadLeaderTeam() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await SupabaseService.withRetry(
        () => _supabase.client.rpc('ensure_leader_team'),
      );
      if (res is Map<String, dynamic>) {
        _team = TeamModel.fromJson(res);
      } else if (res is Map) {
        _team = TeamModel.fromJson(Map<String, dynamic>.from(res));
      }

      if (_team != null) {
        await loadTeamData(_team!.id);
        await fetchInvitesAndRequests();
        await fetchConnectionHistory();
        return _team!.id;
      }
      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      _isLoading = false;
      // Preserve existing loaded team/members if this was only a transient refresh failure
      if (_team == null) {
        _errorMessage = 'அணி விவரங்களை ஏற்றுவதில் பிழை: ${_extractPgError(e)}';
      }
      notifyListeners();
      return _team?.id;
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

      // 2. Fetch stats & members via RPC (with direct table fallback)
      bool loadedFromRpc = false;
      try {
        final statsRes = await _supabase.client.rpc(
          'get_leader_dashboard_stats',
          params: {'p_team_id': teamId},
        );

        if (statsRes is Map) {
          if (statsRes['members'] != null) {
            final memList = statsRes['members'] as List;
            _members = memList.map((m) => TeamMemberModel.fromJson(Map<String, dynamic>.from(m as Map))).toList();
            loadedFromRpc = true;
          }
          if (statsRes['inactive_alerts'] != null) {
            final inactList = statsRes['inactive_alerts'] as List;
            _inactiveMembers = inactList.map((m) => TeamMemberModel.fromJson(Map<String, dynamic>.from(m as Map))).toList();
          }
          if (statsRes['groups'] != null) {
            final grpList = statsRes['groups'] as List;
            _groups = grpList.map((g) => Map<String, dynamic>.from(g as Map)).toList();
          }
        }
      } catch (rpcErr) {
        debugPrint('get_leader_dashboard_stats note: $rpcErr');
      }

      // Direct fallback query on team_members if RPC failed or returned empty
      if (!loadedFromRpc || _members.isEmpty) {
        try {
          final directRes = await _supabase.client
              .from('team_members')
              .select('id, team_id, member_id, group_id, status, profiles:member_id(full_name, handle, photo_url, party_position, ward)')
              .eq('team_id', teamId)
              .neq('status', 'removed');
          final rows = directRes as List;
          if (rows.isNotEmpty) {
            _members = rows.map((r) => TeamMemberModel.fromJson(Map<String, dynamic>.from(r as Map))).toList();
          }
        } catch (directErr) {
          debugPrint('Direct team_members fallback note: $directErr');
        }
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = 'அணி விவரங்களை ஏற்றுவதில் பிழை: ${_extractPgError(e)}';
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
      await fetchConnectionHistory();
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
      await fetchConnectionHistory();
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
      await fetchConnectionHistory();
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
      await fetchConnectionHistory();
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

  /// Fetch full Handle Connection History (invites, requests, accepted, rejected, cancelled)
  Future<void> fetchConnectionHistory() async {
    try {
      final res = await _supabase.client.rpc('get_handle_connection_history');
      if (res is Map) {
        final list = res['history'] as List? ?? [];
        _connectionHistory = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _historyStats = {
          'total_events': res['total_events'] ?? _connectionHistory.length,
          'accepted_count': res['accepted_count'] ?? 0,
          'pending_count': res['pending_count'] ?? 0,
        };
        notifyListeners();
      }
    } catch (_) {
      // Safe fallback if RPC hasn't been migrated yet: synthesize from incoming + outgoing
      _connectionHistory = [
        ..._incomingRequests.map((r) => {...r, 'direction': 'incoming', 'other_name': r['sender_name'], 'other_handle': r['sender_handle']}),
        ..._outgoingRequests.map((r) => {...r, 'direction': 'outgoing', 'other_name': r['recipient_name'], 'other_handle': r['recipient_handle']}),
      ];
      notifyListeners();
    }
  }

  /// Create a new Sub-Group / Team inside the Leader's Team (e.g. 'Ward 5', 'Video Team')
  Future<bool> createTeamGroup(String name) async {
    _errorMessage = null;
    try {
      if (_team == null) await ensureAndLoadLeaderTeam();
      if (_team == null) return false;

      await _supabase.client.rpc('create_team_group', params: {
        'p_team_id': _team!.id,
        'p_name': name.trim(),
      });
      await loadTeamData(_team!.id);
      return true;
    } catch (e) {
      _errorMessage = _extractPgError(e);
      notifyListeners();
      return false;
    }
  }

  /// Assign a member to a Sub-Group (or null to remove from group)
  Future<bool> assignMemberToGroup(String memberId, String? groupId) async {
    if (_team == null) return false;
    _errorMessage = null;
    try {
      await _supabase.client.rpc('assign_member_group', params: {
        'p_team_id': _team!.id,
        'p_member_id': memberId,
        'p_group_id': groupId,
      });
      await loadTeamData(_team!.id);
      return true;
    } catch (e) {
      _errorMessage = _extractPgError(e);
      notifyListeners();
      return false;
    }
  }

  /// Fetch user's in-app notifications
  Future<void> fetchNotifications() async {
    final user = _supabase.currentUser;
    if (user == null) return;
    try {
      final res = await _supabase.client
          .from('notifications')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(50);
      _notifications = (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      notifyListeners();
    } catch (_) {}
  }

  /// Mark all notifications as read
  Future<void> markAllNotificationsRead() async {
    final user = _supabase.currentUser;
    if (user == null) return;
    try {
      await _supabase.client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', user.id)
          .eq('is_read', false);
      for (final n in _notifications) {
        n['is_read'] = true;
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Authorized ownership transfer by Team Leader (Phase 10D)
  Future<bool> transferLeadership(String newLeaderId) async {
    if (_team == null) return false;
    _errorMessage = null;
    try {
      await _supabase.client.rpc('transfer_team_leadership', params: {
        'p_team_id': _team!.id,
        'p_new_leader_id': newLeaderId,
      });
      await loadTeamData(_team!.id);
      return true;
    } catch (e) {
      _errorMessage = _extractPgError(e);
      notifyListeners();
      return false;
    }
  }

  /// Subscribe to Supabase Realtime updates for Friend Requests, Team Memberships & Notifications (Phase 2 & 6)
  void subscribeRealtime({required bool isLeader, String? teamId}) {
    final user = _supabase.currentUser;
    if (user == null) return;

    unsubscribeRealtime();
    final channel = _supabase.client.channel('team_realtime_${user.id}');

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'team_invites_requests',
          callback: (_) async {
            await fetchInvitesAndRequests();
            await fetchConnectionHistory();
            if (isLeader && teamId != null) {
              await loadTeamData(teamId);
            } else if (!isLeader) {
              await loadMemberTeamState();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'team_members',
          callback: (_) async {
            if (isLeader && teamId != null) {
              await loadTeamData(teamId);
            } else if (!isLeader) {
              await loadMemberTeamState();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (_) => fetchNotifications(),
        )
        .subscribe();

    _teamRealtimeChannel = channel;
    fetchNotifications();
  }

  void unsubscribeRealtime() {
    if (_teamRealtimeChannel != null) {
      _supabase.client.removeChannel(_teamRealtimeChannel!);
      _teamRealtimeChannel = null;
    }
  }

  @override
  void dispose() {
    unsubscribeRealtime();
    super.dispose();
  }
}
