import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

/// Backend URL. With a USB phone run `adb reverse tcp:4000 tcp:4000` and keep the default,
/// or build with --dart-define=API_BASE=https://your-server.example.com
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:4000');

class ApiError implements Exception {
  final String message;
  final int? status;
  final bool network;

  /// Extra fields from the server, e.g. retry_after (seconds) or attempts_left.
  final Map<String, dynamic> data;

  const ApiError(this.message, {this.status, this.network = false, this.data = const {}});

  int? get retryAfter => (data['retry_after'] as num?)?.toInt();

  int? get attemptsLeft => (data['attempts_left'] as num?)?.toInt();

  @override
  String toString() => message;
}

class Api {
  static final instance = Api._();
  Api._();

  static const _timeout = Duration(seconds: 20);
  final _client = http.Client();

  String? token;
  void Function()? onUnauthorized;

  Uri uri(String path, [Map<String, Object?>? query]) {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && '$v'.isNotEmpty) q[k] = '$v';
    });
    return Uri.parse('$apiBase/api$path').replace(queryParameters: q.isEmpty ? null : q);
  }

  Future<dynamic> get(String path, {Map<String, Object?>? query}) => _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {});

  Future<dynamic> put(String path, [Object? body]) => _send('PUT', path, body: body ?? const {});

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<Uint8List> getBytes(String path, {Map<String, Object?>? query}) async {
    final req = http.Request('GET', uri(path, query))..headers['Accept'] = 'application/pdf';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(_timeout)).timeout(_timeout);
    } catch (_) {
      throw const ApiError('network', network: true);
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return res.bodyBytes;
    if (res.statusCode == 401 && token != null) onUnauthorized?.call();
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {}
    final message = data is Map && data['error'] is String ? data['error'] as String : 'HTTP ${res.statusCode}';
    throw ApiError(message, status: res.statusCode, data: data is Map ? Map<String, dynamic>.from(data) : const {});
  }

  Future<dynamic> _send(String method, String path, {Map<String, Object?>? query, Object? body}) async {
    final req = http.Request(method, uri(path, query))
      ..headers['Accept'] = 'application/json'
      ..headers['Content-Type'] = 'application/json; charset=utf-8';
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) req.bodyBytes = utf8.encode(jsonEncode(body));

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(_timeout)).timeout(_timeout);
    } catch (_) {
      throw const ApiError('network', network: true);
    }

    dynamic data;
    if (res.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    if (res.statusCode == 401 && token != null) onUnauthorized?.call();
    final message = data is Map && data['error'] is String ? data['error'] as String : 'HTTP ${res.statusCode}';
    throw ApiError(message, status: res.statusCode, data: data is Map ? Map<String, dynamic>.from(data) : const {});
  }
}
