import 'dart:ui';
import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// System notifications for live app notifications (new requests, request updates, messages).
///
/// Notifications arrive over the realtime socket while the app is running (foreground or
/// background). The unread count is shown as the notification number, which launchers that
/// support badges display on the app icon. Push while the app is fully closed would need FCM.
class Notifier {
  Notifier._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Called when the user taps a notification: (type, refId).
  static void Function(String type, int? refId)? onTap;
  static Map<String, dynamic>? _pendingTap;

  static const _channels = {
    'requests': AndroidNotificationChannel(
      'requests',
      'Blood requests',
      description: 'New blood requests and emergency alerts',
      importance: Importance.high,
    ),
    'updates': AndroidNotificationChannel('updates', 'Request updates', description: 'Status of your requests'),
    'messages': AndroidNotificationChannel('messages', 'Messages', description: 'Chat messages'),
  };

  static Future<void> init() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_notify')),
        onDidReceiveNotificationResponse: (r) => _handle(r.payload),
      );
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      for (final c in _channels.values) {
        await android?.createNotificationChannel(c);
      }
      // App opened by tapping a notification
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) _handle(launch?.notificationResponse?.payload);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  /// Android 13+ asks the user once.
  static Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  static void _handle(String? payload) {
    if (payload == null) return;
    try {
      final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);
      if (onTap == null) {
        _pendingTap = data; // delivered once the home screen registers [onTap]
      } else {
        onTap!('${data['type']}', (data['ref_id'] as num?)?.toInt());
      }
    } catch (_) {}
  }

  /// Delivers a tap that happened before the app was ready.
  static void flushPendingTap() {
    final data = _pendingTap;
    _pendingTap = null;
    if (data != null && onTap != null) onTap!('${data['type']}', (data['ref_id'] as num?)?.toInt());
  }

  static String _channelFor(String type) => switch (type) {
    'message' => 'messages',
    'new_request' || 'emergency_request' => 'requests',
    _ => 'updates',
  };

  /// Shows [n] (a notification from the API) with [badge] as the unread count.
  static Future<void> show(Map n, {required bool bangla, required int badge}) async {
    if (!_ready) return;
    final type = '${n['type']}';
    final channel = _channels[_channelFor(type)]!;
    String pick(String key) {
      final bn = n['${key}_bn'];
      return bangla && bn is String && bn.isNotEmpty ? bn : '${n[key] ?? ''}';
    }

    final urgent = n['priority'] == 'critical' || n['priority'] == 'urgent';
    try {
      await _plugin.show(
        id: (n['notification_id'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: pick('title'),
        body: pick('body'),
        payload: jsonEncode({'type': type, 'ref_id': n['ref_id']}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: urgent ? Importance.max : channel.importance,
            priority: urgent ? Priority.max : Priority.defaultPriority,
            number: badge,
            color: const Color(0xFFD7263D),
            styleInformation: BigTextStyleInformation(pick('body')),
          ),
        ),
      );
    } catch (_) {}
  }

  /// Removes shown notifications (and with them the launcher badge).
  static Future<void> clearAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
