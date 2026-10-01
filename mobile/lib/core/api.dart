import 'dart:convert';
import 'package:http/http.dart' as http;

/// Backend URL. With a USB phone run `adb reverse tcp:4000 tcp:4000` and keep the default,
/// or build with --dart-define=API_BASE=https://your-server.onrender.com
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:4000');

class ApiError implements Exception {
  final String message;
  final int? status;
  ApiError(this.message, [this.status]);
  @override
  String toString() => message;
}

class Api {
  static final Api instance = Api._();
  Api._();

  String? token;
  void Function()? onUnauthorized;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = query?.map((k, v) => MapEntry(k, '$v'))
      ?..removeWhere((k, v) => v == 'null' || v.isEmpty);
    return Uri.parse('$apiBase/api$path').replace(queryParameters: (q == null || q.isEmpty) ? null : q);
  }

  dynamic _handle(http.Response r) {
    dynamic body;
    try {
      body = r.body.isEmpty ? null : jsonDecode(r.body);
    } catch (_) {}
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    if (r.statusCode == 401 && token != null) onUnauthorized?.call();
    throw ApiError((body is Map ? body['error'] : null) ?? 'Request failed (${r.statusCode})', r.statusCode);
  }

  Future<dynamic> _send(Future<http.Response> Function() f) async {
    try {
      return _handle(await f().timeout(const Duration(seconds: 20)));
    } on ApiError {
      rethrow;
    } catch (_) {
      throw ApiError('Cannot reach the server. Check your connection.');
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => http.get(_uri(path, query), headers: _headers));
  Future<dynamic> post(String path, [Object? body]) =>
      _send(() => http.post(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));
  Future<dynamic> put(String path, [Object? body]) =>
      _send(() => http.put(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));
  Future<dynamic> delete(String path) => _send(() => http.delete(_uri(path), headers: _headers));
}
