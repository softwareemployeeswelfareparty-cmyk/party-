import 'package:flutter/material.dart';
import '../../core/models/team_model.dart';
import '../../core/services/supabase_service.dart';

class GamificationProvider extends ChangeNotifier {
  final SupabaseService _supabase = SupabaseService.instance;

  int _totalPoints = 0;
  List<BadgeItem> _earnedBadges = [];
  BadgeItem? _recentlyUnlockedBadge;
  bool _isLoading = false;

  int get totalPoints => _totalPoints;
  List<BadgeItem> get earnedBadges => _earnedBadges;
  BadgeItem? get recentlyUnlockedBadge => _recentlyUnlockedBadge;
  bool get isLoading => _isLoading;

  Future<void> loadGamificationData() async {
    final user = _supabase.currentUser;
    if (user == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      final res = await _supabase.client.rpc('get_member_home_data');
      if (res is Map) {
        _totalPoints = res['total_points'] as int? ?? 0;
        if (res['badges'] != null) {
          final bList = res['badges'] as List;
          _earnedBadges = bList.map((b) => BadgeItem.fromJson(b)).toList();
        }
      }
      _isLoading = false;
      notifyListeners();
    } catch (_) {
      _isLoading = false;
      notifyListeners();
    }
  }

  void triggerBadgeCelebration(BadgeItem badge) {
    _recentlyUnlockedBadge = badge;
    notifyListeners();
  }

  void clearBadgeCelebration() {
    _recentlyUnlockedBadge = null;
    notifyListeners();
  }
}
