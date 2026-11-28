// Cliente HTTP para el backend de vault (backend/solana-vault/server.js).
// Normaliza todos los fallos en ApiException con un mensaje listo para la UI.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum ApiErrorKind { offline, timeout, notFound, server, invalid }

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

  ApiClient({String? baseUrl, this.timeout = const Duration(seconds: 8), http.Client? client})
    : baseUrl = baseUrl ?? resolveApiBaseUrl(),
      _client = client ?? http.Client();

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<Map<String, dynamic>> getJson(String path, {Duration? timeout}) =>
      _send(() => _client.get(_uri(path), headers: {'Accept': 'application/json'}), timeout ?? this.timeout);

  Future<Map<String, dynamic>> postJson(String path, [Map<String, dynamic> body = const {}, Duration? timeout]) => _send(
    () => _client.post(_uri(path), headers: {'Content-Type': 'application/json', 'Accept': 'application/json'}, body: jsonEncode(body)),
    timeout ?? this.timeout,
  );

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call, Duration limit) async {
    http.Response res;
    try {
      res = await call().timeout(limit);
    } on TimeoutException {
      throw const ApiException(ApiErrorKind.timeout, 'El servidor tardó demasiado en responder.');
    } on http.ClientException {
      // Cubre conexión rechazada, DNS, CORS en web y caídas de red.
      throw const ApiException(ApiErrorKind.offline, 'Sin conexión con el servidor de SplitYield.');
    }

    Map<String, dynamic> body = const {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        throw ApiException(ApiErrorKind.invalid, 'Respuesta inválida del servidor (${res.statusCode}).', statusCode: res.statusCode);
      }
    }

    if (res.statusCode == 404) {
      throw ApiException(ApiErrorKind.notFound, _messageOf(body, 'No encontrado en el servidor.'), statusCode: 404);
    }
    if (res.statusCode >= 400) {
      throw ApiException(ApiErrorKind.server, _messageOf(body, 'Error del servidor (${res.statusCode}).'), statusCode: res.statusCode);
    }
    return body;
  }

  String _messageOf(Map<String, dynamic> body, String fallback) {
    final err = body['error'];
    if (err is String && err.isNotEmpty) return err;
    if (err is Map && err['message'] is String) return err['message'] as String;
    return fallback;
  }

  // ── Métodos de vault (operaciones que NO requieren firma del usuario) ──

  /// Solicita reembolso en SOL al backend (el backend firma la TX).
  Future<Map<String, dynamic>> vaultRefundSOL(String toAddress, double solAmount, {String? reason}) =>
      postJson('/api/vault/refund', {
        'toAddress': toAddress,
        'solAmount': solAmount,
        if (reason != null) 'reason': reason,
      }, const Duration(seconds: 30));

  /// Solicita reembolso en USDC al backend.
  Future<Map<String, dynamic>> vaultRefundUSDC(String toAddress, double usdcAmount, {String? reason}) =>
      postJson('/api/vault/refund-usdc', {
        'toAddress': toAddress,
        'usdcAmount': usdcAmount,
        if (reason != null) 'reason': reason,
      }, const Duration(seconds: 30));

  /// Liquidación final en SOL.
  Future<Map<String, dynamic>> vaultSettleSOL(String toAddress, double solAmount, {String? groupName}) =>
      postJson('/api/vault/settle', {
        'toAddress': toAddress,
        'solAmount': solAmount,
        if (groupName != null) 'groupName': groupName,
      }, const Duration(seconds: 30));

  /// Liquidación final en USDC.
  Future<Map<String, dynamic>> vaultSettleUSDC(String toAddress, double usdcAmount, {String? groupName}) =>
      postJson('/api/vault/settle-usdc', {
        'toAddress': toAddress,
        'usdcAmount': usdcAmount,
        if (groupName != null) 'groupName': groupName,
      }, const Duration(seconds: 30));

  /// Información general del vault (SOL).
  Future<Map<String, dynamic>> vaultInfo() => getJson('/api/vault/info');

  /// Información del vault USDC.
  Future<Map<String, dynamic>> vaultUsdcInfo() => getJson('/api/vault/usdc-info');

  /// Balance de un bote específico.
  Future<Map<String, dynamic>> boteBalance(int boteId) => getJson('/api/bote/$boteId/balance');
}
