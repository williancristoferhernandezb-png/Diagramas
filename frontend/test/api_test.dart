import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:splityield/api.dart';

ApiClient _client(Future<http.Response> Function(http.Request) handler, {Duration timeout = const Duration(seconds: 2)}) =>
    ApiClient(baseUrl: 'http://test.local:3456', timeout: timeout, client: MockClient(handler));

void main() {
  test('normaliza la URL del backend (esquema y barra final)', () {
    expect(normalizeBaseUrl('splityield.onrender.com/'), 'https://splityield.onrender.com');
    expect(normalizeBaseUrl(' http://localhost:3456 '), 'http://localhost:3456');
  });

  test('devuelve el JSON cuando la respuesta es 200', () async {
    final api = _client((_) async => http.Response(jsonEncode({'connected': true, 'slot': 42}), 200));
    final res = await api.getJson('/api/status');
    expect(res['slot'], 42);
  });

  test('una caída de red se traduce a ApiErrorKind.offline', () async {
    final api = _client((_) async => throw http.ClientException('connection refused'));
    expect(
      () => api.getJson('/api/status'),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.offline)),
    );
  });

  test('un servidor que no responde a tiempo se traduce a timeout', () async {
    final api = _client(
      (_) => Completer<http.Response>().future, // nunca completa
      timeout: const Duration(milliseconds: 50),
    );
    expect(
      () => api.getJson('/api/status'),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.timeout)),
    );
  });

  test('404 se expone como notFound (el bote ya no existe)', () async {
    final api = _client((_) async => http.Response(jsonEncode({'error': 'Bote no encontrado'}), 404));
    await expectLater(
      api.getJson('/api/bote/9/balance'),
      throwsA(isA<ApiException>()
          .having((e) => e.isNotFound, 'isNotFound', true)
          .having((e) => e.message, 'message', 'Bote no encontrado')),
    );
  });

  test('500 usa el mensaje del servidor cuando existe', () async {
    final api = _client((_) async => http.Response(jsonEncode({'error': 'Ejecuta /api/setup primero'}), 500));
    await expectLater(
      api.postJson('/api/bote/crear', {'nombre': 'x'}),
      throwsA(isA<ApiException>()
          .having((e) => e.kind, 'kind', ApiErrorKind.server)
          .having((e) => e.message, 'message', 'Ejecuta /api/setup primero')),
    );
  });

  test('500 sin cuerpo usa un mensaje genérico con el código', () async {
    final api = _client((_) async => http.Response('', 503));
    await expectLater(
      api.getJson('/api/status'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('503'))),
    );
  });

  test('cuerpo que no es JSON se trata como respuesta inválida', () async {
    final api = _client((_) async => http.Response('<html>proxy error</html>', 200));
    await expectLater(
      api.getJson('/api/status'),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.invalid)),
    );
  });

  // ── Tests para métodos de vault ──

  test('vaultRefundUSDC envía POST correcto y devuelve la respuesta', () async {
    final api = _client((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/api/vault/refund-usdc');
      final body = jsonDecode(req.body) as Map;
      expect(body['toAddress'], 'ABC123');
      expect(body['usdcAmount'], 50.0);
      expect(body['reason'], 'Cancelación de Viaje');
      return http.Response(jsonEncode({'success': true, 'signature': 'txSig123'}), 200);
    });
    final res = await api.vaultRefundUSDC('ABC123', 50.0, reason: 'Cancelación de Viaje');
    expect(res['success'], true);
    expect(res['signature'], 'txSig123');
  });

  test('vaultRefundSOL envía POST a /api/vault/refund', () async {
    final api = _client((req) async {
      expect(req.url.path, '/api/vault/refund');
      final body = jsonDecode(req.body) as Map;
      expect(body['solAmount'], 0.25);
      return http.Response(jsonEncode({'success': true, 'signature': 'solTx'}), 200);
    });
    final res = await api.vaultRefundSOL('XYZ', 0.25);
    expect(res['success'], true);
  });

  test('vaultSettleUSDC envía POST a /api/vault/settle-usdc', () async {
    final api = _client((req) async {
      expect(req.url.path, '/api/vault/settle-usdc');
      final body = jsonDecode(req.body) as Map;
      expect(body['usdcAmount'], 100.0);
      expect(body['groupName'], 'Viaje Tulum');
      return http.Response(jsonEncode({'success': true, 'signature': 'settleUsdcTx'}), 200);
    });
    final res = await api.vaultSettleUSDC('DEST', 100.0, groupName: 'Viaje Tulum');
    expect(res['success'], true);
  });

  test('vaultSettleSOL envía POST a /api/vault/settle', () async {
    final api = _client((req) async {
      expect(req.url.path, '/api/vault/settle');
      final body = jsonDecode(req.body) as Map;
      expect(body['solAmount'], 0.5);
      return http.Response(jsonEncode({'success': true, 'signature': 'settleSolTx'}), 200);
    });
    final res = await api.vaultSettleSOL('DEST', 0.5);
    expect(res['success'], true);
  });

  test('boteBalance lee GET /api/bote/:id/balance', () async {
    final api = _client((req) async {
      expect(req.method, 'GET');
      expect(req.url.path, '/api/bote/3/balance');
      return http.Response(jsonEncode({'currency': 'USDC', 'usdcBalance': 42.5}), 200);
    });
    final res = await api.boteBalance(3);
    expect(res['usdcBalance'], 42.5);
  });

  test('boteBalance para SOL devuelve solBalance', () async {
    final api = _client((req) async {
      return http.Response(jsonEncode({'currency': 'SOL', 'solBalance': 1.5, 'usdcBalance': null}), 200);
    });
    final res = await api.boteBalance(1);
    expect(res['solBalance'], 1.5);
    expect(res['currency'], 'SOL');
  });

  test('vaultRefundUSDC con error 500 lanza ApiException.server', () async {
    final api = _client((_) async => http.Response(jsonEncode({'error': 'Fondos USDC insuficientes'}), 400));
    await expectLater(
      api.vaultRefundUSDC('ADDR', 999.0),
      throwsA(isA<ApiException>()
          .having((e) => e.kind, 'kind', ApiErrorKind.server)
          .having((e) => e.message, 'msg', 'Fondos USDC insuficientes')),
    );
  });
}
