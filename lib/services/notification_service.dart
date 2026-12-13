import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import '../screens/hunt_detail_screen.dart';

/// F7: FCM notifications with a deep link to a hunt.
/// Payload: data { hunt_id: <huntId>, event_id: <optional, for de-duplication> }.
class NotificationService {
  static final navKey = GlobalKey<NavigatorState>();
  static final permission = ValueNotifier<AuthorizationStatus?>(null);
  static final _handled = <String>{};

  static Future<void> init() async {
    final fm = FirebaseMessaging.instance;
    try {
      final settings = await fm.requestPermission();
      permission.value = settings.authorizationStatus;
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('FCM: notification permission denied');
        return;
      }
      debugPrint('FCM token: ${await fm.getToken()}');
    } catch (e) {
      debugPrint('FCM init failed: $e');
      return;
    }

    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m));

    final initial = await fm.getInitialMessage();
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(seconds: 1), () => _open(initial)));
    }
  }

  // The same event is only handled once per app run.
  static bool _firstTime(RemoteMessage m) {
    final key = (m.data['event_id'] as String?) ?? m.messageId ?? '${m.data['hunt_id']}|${m.sentTime}';
    return _handled.add(key);
  }

  static void _onForeground(RemoteMessage m) {
    if (!_firstTime(m)) return;
    final ctx = navKey.currentContext;
    if (ctx == null) return;
    final huntId = m.data['hunt_id'] as String?;
    showDialog<void>(
      context: ctx,
      builder: (_) => AlertDialog(
        title: Text(m.notification?.title ?? 'ARQuest'),
        content: Text(m.notification?.body ?? 'You have an update.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Dismiss')),
          if (huntId != null)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _go(huntId);
              },
              child: const Text('Open hunt'),
            ),
        ],
      ),
    );
  }

  static void _open(RemoteMessage m) {
    if (!_firstTime(m)) return;
    final huntId = m.data['hunt_id'] as String?;
    if (huntId != null) _go(huntId);
  }

  static void _go(String huntId) {
    if (FirebaseAuth.instance.currentUser == null) return; // must be signed in to view a hunt
    navKey.currentState?.push(MaterialPageRoute(builder: (_) => HuntDetailScreen(huntId: huntId)));
  }
}