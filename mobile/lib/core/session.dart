import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'api.dart';

/// App-wide state: logged-in user, feature flags, realtime socket.
class Session extends ChangeNotifier {
  Map<String, dynamic>? user;
  Map<String, bool> modules = {};
  io.Socket? socket;
  bool ready = false;
  int unread = 0;

  bool on(String module) => modules[module] ?? false;
  bool get loggedIn => user != null;
  int get userId => user?['user_id'] ?? 0;
  bool get isAdmin => user?['role'] == 'admin';

  Future<void> init() async {
    Api.instance.onUnauthorized = () => logout();
    await loadModules();
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString('token');
    if (t != null) {
      Api.instance.token = t;
      try {
        user = Map<String, dynamic>.from(await Api.instance.get('/auth/me'));
        _connectSocket();
        refreshUnread();
      } catch (_) {
        Api.instance.token = null;
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> loadModules() async {
    try {
      final m = await Api.instance.get('/config/modules') as Map;
      modules = m.map((k, v) => MapEntry(k as String, v == true));
    } catch (_) {
      // Offline: assume core modules so the login screen can still show a clear error
      modules = {'auth': true};
    }
  }

  Future<void> loginWith(Map<String, dynamic> res) async {
    Api.instance.token = res['token'];
    user = Map<String, dynamic>.from(res['user']);
    (await SharedPreferences.getInstance()).setString('token', res['token']);
    await loadModules();
    _connectSocket();
    refreshUnread();
    notifyListeners();
  }

  Future<void> refreshUser() async {
    user = Map<String, dynamic>.from(await Api.instance.get('/auth/me'));
    notifyListeners();
  }

  void clearUnread() {
    unread = 0;
    notifyListeners();
  }

  Future<void> refreshUnread() async {
    if (!on('notifications')) return;
    try {
      unread = (await Api.instance.get('/notifications/unread-count'))['count'];
      notifyListeners();
    } catch (_) {}
  }

  void _connectSocket() {
    socket?.dispose();
    socket = io.io(
      apiBase,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': Api.instance.token}).enableReconnection().build(),
    );
    socket!.on('notification', (_) {
      unread++;
      notifyListeners();
    });
  }

  Future<void> logout() async {
    socket?.dispose();
    socket = null;
    Api.instance.token = null;
    user = null;
    unread = 0;
    (await SharedPreferences.getInstance()).remove('token');
    notifyListeners();
  }
}
