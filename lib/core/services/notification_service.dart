import 'dart:async';
import 'package:app_links/app_links.dart';

class NotificationService {
  static NotificationService? _instance;
  static NotificationService get instance => _instance ??= NotificationService._();

  NotificationService._();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;

  final _deepLinkStreamController = StreamController<String>.broadcast();
  Stream<String> get deepLinkStream => _deepLinkStreamController.stream;

  /// Preserved pending task token if user opened a deep link before logging in (Phase 5)
  String? pendingTaskToken;

  Future<void> initialize() async {
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        handleIncomingDeepLink(initialUri.toString());
      }
    } catch (_) {}

    _linkSub?.cancel();
    _linkSub = _appLinks.uriLinkStream.listen((uri) {
      handleIncomingDeepLink(uri.toString());
    }, onError: (_) {});
  }

  void handleIncomingDeepLink(String url) {
    final token = extractTaskIdFromDeepLink(url);
    if (token != null && token.isNotEmpty) {
      pendingTaskToken = token;
      _deepLinkStreamController.add(token);
    }
  }

  /// Parses opaque share token or task identifier from deep link
  /// e.g. https://partytask.tn/task/evening-campaign?t=<share_token>
  /// or tvktracker://task/<share_token>
  static String? extractTaskIdFromDeepLink(String url) {
    try {
      final uri = Uri.parse(url.trim());
      final queryToken = uri.queryParameters['t']?.trim();
      if (queryToken != null && queryToken.isNotEmpty) {
        return queryToken;
      }
      if (uri.pathSegments.contains('task')) {
        final idx = uri.pathSegments.indexOf('task');
        if (idx + 1 < uri.pathSegments.length && uri.pathSegments[idx + 1].isNotEmpty) {
          return uri.pathSegments[idx + 1];
        }
      }
      if (uri.host == 'task') {
        return uri.pathSegments.isNotEmpty && uri.pathSegments.first.isNotEmpty
            ? uri.pathSegments.first
            : null;
      }
    } catch (_) {}
    return null;
  }

  void dispose() {
    _linkSub?.cancel();
    _deepLinkStreamController.close();
  }
}
