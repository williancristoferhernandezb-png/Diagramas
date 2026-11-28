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
}
