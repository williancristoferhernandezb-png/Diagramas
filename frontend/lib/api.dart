// Cliente HTTP para el backend de vault (backend/solana-vault/server.js).
// Normaliza todos los fallos en ApiException con un mensaje listo para la UI.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'l10n.dart';

enum ApiErrorKind { offline, timeout, unauthorized, notFound, server, invalid }

class ApiException implements Exception {
  final ApiErrorKind kind;
  final String message;
  final int? statusCode;

  const ApiException(this.kind, this.message, {this.statusCode});

  /// Un 404 indica que el recurso no existe (p. ej. el servidor se reinició y perdió el bote).
  bool get isNotFound => kind == ApiErrorKind.notFound;

  @override
  String toString() => 'ApiException($kind, $statusCode): $message';
}

/// Acepta la URL con o sin esquema y quita las barras finales.
String normalizeBaseUrl(String raw) {
  final url = raw.trim().replaceAll(RegExp(r'/+$'), '');
  return url.contains('://') ? url : 'https://$url';
}

/// Resuelve la URL base del backend.
/// - `--dart-define=API_BASE_URL=...` gana siempre.
/// - Web: mismo host que sirve la app, puerto 3456 (igual que solana_bridge.js).
/// - Android emulador: 10.0.2.2 apunta al localhost de la máquina anfitriona.
String resolveApiBaseUrl() {
  const fromEnv = String.fromEnvironment('API_BASE_URL');
  if (fromEnv.isNotEmpty) return normalizeBaseUrl(fromEnv);
  if (kIsWeb) {
    final host = Uri.base.host.isEmpty ? 'localhost' : Uri.base.host;
    return 'http://$host:3456';
  }
  if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:3456';
  return 'http://localhost:3456';
}

class ApiClient {
  final String baseUrl;
  final Duration timeout;
  final http.Client _client;

  /// Token de sesión (JWT). Si está, se envía en cada petición.
  String? token;

  ApiClient({String? baseUrl, this.timeout = const Duration(seconds: 8), http.Client? client})
    : baseUrl = baseUrl ?? resolveApiBaseUrl(),
      _client = client ?? http.Client();

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Map<String, String> _headers({bool json = false}) => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<Map<String, dynamic>> getJson(String path, {Duration? timeout}) =>
      _send(() => _client.get(_uri(path), headers: _headers()), timeout ?? this.timeout);

  Future<Map<String, dynamic>> postJson(String path, [Map<String, dynamic> body = const {}, Duration? timeout]) =>
      _send(() => _client.post(_uri(path), headers: _headers(json: true), body: jsonEncode(body)), timeout ?? this.timeout);

  Future<Map<String, dynamic>> patchJson(String path, [Map<String, dynamic> body = const {}, Duration? timeout]) =>
      _send(() => _client.patch(_uri(path), headers: _headers(json: true), body: jsonEncode(body)), timeout ?? this.timeout);

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call, Duration limit) async {
    http.Response res;
    try {
      res = await call().timeout(limit);
    } on TimeoutException {
      throw ApiException(ApiErrorKind.timeout, L10n.t('El servidor tardó demasiado en responder.', 'The server took too long to respond.'));
    } on http.ClientException {
      // Cubre conexión rechazada, DNS, CORS en web y caídas de red.
      throw ApiException(ApiErrorKind.offline, L10n.t('Sin conexión con el servidor de Pernil.', 'Unable to reach the Pernil server.'));
    }

    Map<String, dynamic> body = const {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        throw ApiException(
          ApiErrorKind.invalid,
          L10n.t('Respuesta inválida del servidor (${res.statusCode}).', 'Invalid server response (${res.statusCode}).'),
          statusCode: res.statusCode,
        );
      }
    }

    if (res.statusCode == 401) {
      throw ApiException(
        ApiErrorKind.unauthorized,
        _messageOf(body, L10n.t('Tu sesión expiró. Vuelve a iniciar sesión.', 'Your session expired. Please sign in again.')),
        statusCode: 401,
      );
    }
    if (res.statusCode == 404) {
      throw ApiException(
        ApiErrorKind.notFound,
        _messageOf(body, L10n.t('No encontrado en el servidor.', 'Not found on server.')),
        statusCode: 404,
      );
    }
    if (res.statusCode >= 400) {
      throw ApiException(
        ApiErrorKind.server,
        _messageOf(body, L10n.t('Error del servidor (${res.statusCode}).', 'Server error (${res.statusCode}).')),
        statusCode: res.statusCode,
      );
    }
    return body;
  }

  String _messageOf(Map<String, dynamic> body, String fallback) {
    final err = body['error'];
    if (err is String && err.isNotEmpty) return L10n.serverMsg(err);
    if (err is Map && err['message'] is String) return L10n.serverMsg(err['message'] as String);
    return fallback;
  }

  // Las operaciones que tocan la cadena pueden tardar: confirmar una transacción toma segundos.
  static const _chain = Duration(seconds: 45);

  // ── Autenticación ──
  Future<Map<String, dynamic>> authConfig() => getJson('/api/auth/config', timeout: const Duration(seconds: 6));
  Future<Map<String, dynamic>> walletNonce(String address) => postJson('/api/auth/wallet/nonce', {'address': address});
  Future<Map<String, dynamic>> walletVerify(String address, String nonce, String signature) =>
      postJson('/api/auth/wallet/verify', {'address': address, 'nonce': nonce, 'signature': signature});
  Future<Map<String, dynamic>> googleAuth(String accessToken) => postJson('/api/auth/google', {'accessToken': accessToken});
  Future<Map<String, dynamic>> register(String email, String password, String name) =>
      postJson('/api/auth/register', {'email': email, 'password': password, 'name': name});
  Future<Map<String, dynamic>> login(String email, String password) => postJson('/api/auth/login', {'email': email, 'password': password});
  Future<Map<String, dynamic>> emailStart(String email) => postJson('/api/auth/email/start', {'email': email});
  Future<Map<String, dynamic>> emailVerify(String email, String code) => postJson('/api/auth/email/verify', {'email': email, 'code': code});

  // ── Perfil ──
  Future<Map<String, dynamic>> me() => getJson('/api/me', timeout: const Duration(seconds: 15));
  Future<Map<String, dynamic>> updateMe(String name) => patchJson('/api/me', {'name': name});
  Future<Map<String, dynamic>> activity({int limit = 100}) => getJson('/api/me/activity?limit=$limit');
  Future<Map<String, dynamic>> faucet(String currency) => postJson('/api/me/faucet', {'currency': currency}, _chain);

  // ── Botes ──
  Future<Map<String, dynamic>> publicGroup(String code) => getJson('/api/public/groups/$code');
  Future<Map<String, dynamic>> groups() => getJson('/api/groups', timeout: const Duration(seconds: 15));
  Future<Map<String, dynamic>> group(String code) => getJson('/api/groups/$code');
  Future<Map<String, dynamic>> createGroup(Map<String, dynamic> body) => postJson('/api/groups', body, _chain);
  Future<Map<String, dynamic>> joinGroup(String code) => postJson('/api/groups/$code/join');
  Future<Map<String, dynamic>> vault(String code) => getJson('/api/groups/$code/vault', timeout: const Duration(seconds: 15));
  Future<Map<String, dynamic>> setProtocol(String code, String protocol) => patchJson('/api/groups/$code/protocol', {'protocol': protocol});
  Future<Map<String, dynamic>> fastForward(String code, int days) => postJson('/api/groups/$code/fast-forward', {'days': days});

  // ── Cobros ──
  Future<Map<String, dynamic>> depositPrepare(String code) => postJson('/api/groups/$code/deposit/prepare', const {}, _chain);
  Future<Map<String, dynamic>> depositLink(String code) => postJson('/api/groups/$code/deposit/link', const {}, _chain);
  Future<Map<String, dynamic>> depositConfirm(String code, String reference, {String? signature}) =>
      postJson('/api/groups/$code/deposit/confirm', {'reference': reference, if (signature != null) 'signature': signature}, _chain);
  Future<Map<String, dynamic>> depositCustodial(String code) => postJson('/api/groups/$code/deposit/custodial', const {}, _chain);
  Future<Map<String, dynamic>> cancel(String code, {String? userId}) => postJson('/api/groups/$code/cancel', {if (userId != null) 'userId': userId}, _chain);

  // ── Votaciones y gastos ──
  Future<Map<String, dynamic>> createPoll(String code, String question, List<String> options) =>
      postJson('/api/groups/$code/polls', {'question': question, 'options': options});
  Future<Map<String, dynamic>> vote(String code, String pollId, int option) => postJson('/api/groups/$code/polls/$pollId/vote', {'option': option});
  Future<Map<String, dynamic>> closePoll(String code, String pollId) => postJson('/api/groups/$code/polls/$pollId/close');
  Future<Map<String, dynamic>> addExpense(String code, Map<String, dynamic> body) => postJson('/api/groups/$code/expenses', body, _chain);
  Future<Map<String, dynamic>> voteExpense(String code, String expenseId, bool approve) =>
      postJson('/api/groups/$code/expenses/$expenseId/vote', {'approve': approve}, _chain);

  // ── Asistencia y cierre ──
  Future<Map<String, dynamic>> openCheckIn(String code) => postJson('/api/groups/$code/checkin/open');
  Future<Map<String, dynamic>> checkIn(String code, {String? userId, bool all = false}) =>
      postJson('/api/groups/$code/checkin', {if (userId != null) 'userId': userId, if (all) 'all': true});
  Future<Map<String, dynamic>> settle(String code) => postJson('/api/groups/$code/settle', const {}, const Duration(seconds: 120));
}
