import 'package:flutter_test/flutter_test.dart';
import 'package:tvk_tracker/core/constants/party_themes.dart';
import 'package:tvk_tracker/core/models/task_model.dart';
import 'package:tvk_tracker/core/models/user_profile_model.dart';
import 'package:tvk_tracker/core/services/notification_service.dart';
import 'package:tvk_tracker/core/utils/link_validator.dart';
import 'package:tvk_tracker/core/utils/task_share_helper.dart';

void main() {
  group('Fake Link Detection & Platform Domain Verification Tests', () {
    test('Valid Instagram Post & Reel URLs pass validation', () {
      final postRes = LinkValidator.validateLink('https://www.instagram.com/p/C7abc123XYZ/', 'instagram');
      expect(postRes.isValid, isTrue);

      final reelRes = LinkValidator.validateLink('https://instagram.com/reel/C8def456UVW/', 'instagram');
      expect(reelRes.isValid, isTrue);
    });

    test('Invalid Instagram URL without post or reel is rejected', () {
      final res = LinkValidator.validateLink('https://www.instagram.com/username/', 'instagram');
      expect(res.isValid, isFalse);
    });

    test('Valid Facebook Post & Watch URLs pass validation', () {
      final fbRes = LinkValidator.validateLink('https://facebook.com/user/posts/123456789', 'facebook');
      expect(fbRes.isValid, isTrue);

      final watchRes = LinkValidator.validateLink('https://fb.watch/v123456/', 'facebook');
      expect(watchRes.isValid, isTrue);
    });

    test('Valid YouTube Watch & Shorts & youtu.be URLs pass validation', () {
      final ytRes = LinkValidator.validateLink('https://www.youtube.com/watch?v=dQw4w9WgXcQ', 'youtube');
      expect(ytRes.isValid, isTrue);

      final shortRes = LinkValidator.validateLink('https://youtube.com/shorts/abc123xyz', 'youtube');
      expect(shortRes.isValid, isTrue);

      final beRes = LinkValidator.validateLink('https://youtu.be/dQw4w9WgXcQ', 'youtube');
      expect(beRes.isValid, isTrue);
    });

    test('Valid X (Twitter) status URLs pass validation', () {
      final xRes = LinkValidator.validateLink('https://x.com/tvkvijayoffl/status/1234567890123456789', 'x');
      expect(xRes.isValid, isTrue);

      final twRes = LinkValidator.validateLink('https://twitter.com/tvkvijayoffl/status/1234567890123456789', 'twitter');
      expect(twRes.isValid, isTrue);
    });

    test('Blocked URL Shorteners (bit.ly, tinyurl, t.co) are strictly rejected', () {
      final bitlyRes = LinkValidator.validateLink('https://bit.ly/3xyz123', 'instagram');
      expect(bitlyRes.isValid, isFalse);

      final tinyRes = LinkValidator.validateLink('https://tinyurl.com/abc456', 'youtube');
      expect(tinyRes.isValid, isFalse);

      final tcoRes = LinkValidator.validateLink('https://t.co/fakeLink789', 'x');
      expect(tcoRes.isValid, isFalse);
    });

    test('Cross-platform domain mismatch is rejected', () {
      // Trying to submit a YouTube link under Instagram platform
      final mismatchRes = LinkValidator.validateLink('https://youtube.com/watch?v=12345', 'instagram');
      expect(mismatchRes.isValid, isFalse);
    });

    test('Malformed URL is rejected', () {
      final malformedRes = LinkValidator.validateLink('not_a_valid_url', 'facebook');
      expect(malformedRes.isValid, isFalse);
    });
  });

  group('Party Themes & Identity Specs Tests', () {
    test('TVK party theme has correct maroon and gold palette', () {
      final tvk = PartyThemes.getTheme('TVK');
      expect(tvk.code, equals('TVK'));
      expect(tvk.nameTa, equals('தமிழக வெற்றிக் கழகம்'));
      expect(tvk.primaryColor.value, equals(0xFF800020)); // Maroon
      expect(tvk.secondaryColor.value, equals(0xFFFFD700)); // Gold
    });

    test('DMK party theme has correct black and red palette', () {
      final dmk = PartyThemes.getTheme('DMK');
      expect(dmk.code, equals('DMK'));
      expect(dmk.nameTa, equals('திராவிட முன்னேற்றக் கழகம்'));
      expect(dmk.primaryColor.value, equals(0xFF1A1A1A));
      expect(dmk.secondaryColor.value, equals(0xFFE50914));
    });

    test('AIADMK party theme has correct green and red palette', () {
      final admk = PartyThemes.getTheme('AIADMK');
      expect(admk.code, equals('AIADMK'));
      expect(admk.nameTa, equals('அனைத்திந்திய அண்ணா திராவிட முன்னேற்றக் கழகம்'));
      expect(admk.primaryColor.value, equals(0xFF1B5E20));
    });

    test('Default fallback theme returns TVK', () {
      final fallback = PartyThemes.getTheme('UNKNOWN_CODE');
      expect(fallback.code, equals('TVK'));
    });
  });

  group('Phase 1-10 Core Models, Share Tokens & Account Status Tests', () {
    test('TaskModel.fromJson parses PostgREST aggregate list counts without crashing', () {
      final task = TaskModel.fromJson({
        'id': 'task-123',
        'team_id': 'team-456',
        'task_number': 7,
        'title': 'Campaign Rally Video',
        'deadline': '2026-12-30T10:00:00Z',
        'platforms': ['instagram', 'x'],
        'priority': 'urgent',
        'share_token': 'opaqueToken999',
        'external_link': 'https://example.com/brief',
        'assigned_count': [
          {'count': 5}
        ],
        'done_count': [
          {'count': 2}
        ],
        'assignment_status': 'in_progress',
        'leader_name': 'Arun',
        'leader_handle': 'arun_leader',
        'attachments': [
          {
            'id': 'att-1',
            'task_id': 'task-123',
            'uploader_role': 'leader',
            'file_path': 'task-123/user/flyer.png',
            'file_name': 'flyer.png',
            'media_type': 'image',
          }
        ],
      });

      expect(task.assignedCount, equals(5));
      expect(task.doneCount, equals(2));
      expect(task.pendingCount, equals(3));
      expect(task.priority, equals('urgent'));
      expect(task.shareToken, equals('opaqueToken999'));
      expect(task.externalLink, equals('https://example.com/brief'));
      expect(task.assignmentStatus, equals('in_progress'));
      expect(task.leaderName, equals('Arun'));
      expect(task.leaderHandle, equals('arun_leader'));
      expect(task.attachments.length, equals(1));
      expect(task.attachments.first.fileName, equals('flyer.png'));
    });

    test('TaskShareHelper uses opaque shareToken when provided and NotificationService parses it', () {
      final link = TaskShareHelper.buildDeepLink('uuid-1', shareToken: 'sec_tok_abc123');
      expect(link, equals('https://partytask.tn/task/task?t=sec_tok_abc123'));

      final extractedCustom = NotificationService.extractTaskIdFromDeepLink(link);
      expect(extractedCustom, equals('sec_tok_abc123'));

      final extractedLegacy = NotificationService.extractTaskIdFromDeepLink(
        'tvktracker://task/sec_tok_legacy',
      );
      expect(extractedLegacy, equals('sec_tok_legacy'));

      final extractedHttps = NotificationService.extractTaskIdFromDeepLink(
        'https://partytask.tn/task/sec_tok_xyz789',
      );
      expect(extractedHttps, equals('sec_tok_xyz789'));
    });

    test('UserProfile.isAccountActive and copyWith preserve user ID while updating handle/status', () {
      final profile = UserProfile(
        id: 'user-id-1',
        partyId: 'party-1',
        role: 'member',
        handle: 'kumar_old',
        fullName: 'Kumar',
        district: 'Chennai',
        constituency: 'T.Nagar',
        ward: '12',
        partyPosition: 'Volunteer',
        showPublicProfile: false,
        accountStatus: 'active',
        createdAt: DateTime.utc(2026, 1, 1),
      );

      expect(profile.isAccountActive, isTrue);

      final renamed = profile.copyWith(handle: 'kumar_new');
      expect(renamed.id, equals('user-id-1'));
      expect(renamed.handle, equals('kumar_new'));
      expect(renamed.isAccountActive, isTrue);

      final deleting = profile.copyWith(accountStatus: 'deleting');
      expect(deleting.isAccountActive, isFalse);
    });
  });
}
