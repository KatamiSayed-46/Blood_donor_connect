import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'api.dart';
import 'notifier.dart';

final navigatorKey = GlobalKey<NavigatorState>();

typedef SocketHandler = dynamic Function(dynamic data);

/// Logged-in user, feature flags (server modules.json) and the realtime socket.
class Session extends ChangeNotifier {
  Map<String, dynamic>? user;
  Map<String, bool> modules = const {};
  bool ready = false;
  bool offline = false;
  int unread = 0;

  /// True while the app is on screen (set by the home screen's lifecycle observer).
  bool foreground = true;

  /// In-app banner for notifications that arrive while the app is open.
  void Function(Map notification)? onForegroundNotification;

  /// Whether the UI is in Bangla (set at startup from the settings).
  bool Function() isBangla = () => false;

  io.Socket? _socket;
  final _rooms = <String>{};

  bool on(String module) => modules[module] ?? false;
  bool get loggedIn => user != null;
  int get userId => (user?['user_id'] as num?)?.toInt() ?? 0;
  bool get isAdmin => user?['role'] == 'admin';
  bool get verified => user?['email_verified'] == true && user?['phone_verified'] == true;

  Future<void> init() async {
    Api.instance.onUnauthorized = logout;
    offline = false;
    try {
      await _loadModules();
      final token = await _prefs((p) => p.getString('token'));
      if (token != null) {
        Api.instance.token = token;
        try {
          user = Map<String, dynamic>.from(await Api.instance.get('/auth/me'));
          _connect();
          refreshUnread();
        } on ApiError catch (e) {
          if (e.network) rethrow;
          await _forgetToken();
        }
      }
    } catch (_) {
      offline = true;
    }
    ready = true;
    notifyListeners();
  }

  Future<void> retry() async {
    ready = false;
    notifyListeners();
    await init();
  }

  Future<void> _loadModules() async {
    final m = await Api.instance.get('/config/modules') as Map;
    modules = m.map((k, v) => MapEntry('$k', v == true));
  }

  Future<void> loginWith(Map res) async {
    Api.instance.token = res['token'] as String;
    user = Map<String, dynamic>.from(res['user'] as Map);
    await _prefs((p) => p.setString('token', res['token'] as String));
    try {
      await _loadModules();
    } catch (_) {}
    _connect();
    refreshUnread();
    notifyListeners();
  }

  Future<void> refreshUser() async {
    user = Map<String, dynamic>.from(await Api.instance.get('/auth/me'));
    notifyListeners();
  }

  void setUser(Map u) {
    user = Map<String, dynamic>.from(u);
    notifyListeners();
  }

  Future<void> refreshUnread() async {
    if (!loggedIn || !on('notifications')) return;
    try {
      unread = ((await Api.instance.get('/notifications/unread-count'))['count'] as num).toInt();
      if (unread == 0) Notifier.clearAll();
      notifyListeners();
    } catch (_) {}
  }

  void clearUnread() {
    unread = 0;
    Notifier.clearAll();
    notifyListeners();
  }

  /// One notification was read in the app.
  void markOneRead() {
    if (unread > 0) unread--;
    if (unread == 0) Notifier.clearAll();
    notifyListeners();
  }

  // ---- Realtime -------------------------------------------------------------

  void _connect() {
    _socket?.dispose();
    _rooms.clear();
    final socket = io.io(
      apiBase,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': Api.instance.token})
          .enableReconnection()
          .disableAutoConnect()
          .build(),
    );
    // Rooms are per-connection on the server, so re-join them after a reconnect.
    socket.onConnect((_) {
      for (final key in _rooms) {
        final i = key.indexOf(':');
        final id = key.substring(i + 1);
        socket.emit('${key.substring(0, i)}:join', id.isEmpty ? null : int.tryParse(id) ?? id);
      }
    });
    socket.on('notification', (data) {
      if (data is! Map || data['channel'] != 'app') return;
      unread++;
      notifyListeners();
      // In the background: system notification with the unread count as badge.
      // In the foreground: let the home screen show an in-app banner instead.
      if (foreground && onForegroundNotification != null) {
        onForegroundNotification!(Map.from(data));
      } else {
        Notifier.show(data, bangla: isBangla(), badge: unread);
      }
    });
    socket.connect();
    _socket = socket;
  }

  void joinRoom(String room, [Object? id]) {
    _rooms.add('$room:${id ?? ''}');
    _socket?.emit('$room:join', id);
  }

  void leaveRoom(String room, [Object? id]) {
    _rooms.remove('$room:${id ?? ''}');
    _socket?.emit('$room:leave', id);
  }

  void listen(String event, SocketHandler handler) => _socket?.on(event, handler);

  void unlisten(String event, SocketHandler handler) => _socket?.off(event, handler);

  void emit(String event, [Object? data]) => _socket?.emit(event, data);

  // ---- Logout ----------------------------------------------------------------

  Future<void> logout() async {
    _socket?.dispose();
    _socket = null;
    _rooms.clear();
    Api.instance.token = null;
    user = null;
    unread = 0;
    Notifier.clearAll();
    await _forgetToken();
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    notifyListeners();
  }

  Future<void> _forgetToken() => _prefs((p) => p.remove('token'));

  Future<T?> _prefs<T>(FutureOr<T> Function(SharedPreferences p) f) async {
    try {
      return await f(await SharedPreferences.getInstance());
    } catch (_) {
      return null;
    }
  }
}
