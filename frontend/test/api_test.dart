import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pernil/api.dart';

ApiClient _client(Future<http.Response> Function(http.Request) handler, {Duration timeout = const Duration(seconds: 2)}) =>
    ApiClient(baseUrl: 'http://test.local:3456', timeout: timeout, client: MockClient(handler));

void main() {
  test('normaliza la URL del backend (esquema y barra final)', () {
    expect(normalizeBaseUrl('pernil.onrender.com/'), 'https://pernil.onrender.com');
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
      (_) => Completer<http.Response>().future,
      timeout: const Duration(milliseconds: 50),
    );
    expect(
      () => api.getJson('/api/status'),
      throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.timeout)),
    );
  });

  test('401 se expone como unauthorized', () async {
    final api = _client(
      (_) async => http.Response(
        jsonEncode({'error': 'Tu sesión expiró'}),
        401,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await expectLater(
      api.me(),
      throwsA(isA<ApiException>()
          .having((e) => e.kind, 'kind', ApiErrorKind.unauthorized)
          .having((e) => e.message, 'message', 'Tu sesión expiró')),
    );
  });

  test('404 se expone como notFound', () async {
    final api = _client((_) async => http.Response(jsonEncode({'error': 'Ese bote no existe'}), 404));
    await expectLater(
      api.group('NOPE00'),
      throwsA(isA<ApiException>()
          .having((e) => e.isNotFound, 'isNotFound', true)
          .having((e) => e.message, 'message', 'Ese bote no existe')),
    );
  });

  test('500 usa el mensaje del servidor cuando existe', () async {
    final api = _client((_) async => http.Response(jsonEncode({'error': 'Falta configurar USDC'}), 500));
    await expectLater(
      api.postJson('/api/groups', {'name': 'x'}),
      throwsA(isA<ApiException>()
          .having((e) => e.kind, 'kind', ApiErrorKind.server)
          .having((e) => e.message, 'message', 'Falta configurar USDC')),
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

  test('envía Authorization Bearer cuando hay token', () async {
    final api = _client((req) async {
      expect(req.headers['Authorization'], 'Bearer jwt-123');
      expect(req.url.path, '/api/me');
      return http.Response(jsonEncode({'user': {'id': 'u_1'}}), 200);
    })..token = 'jwt-123';
    final res = await api.me();
    expect((res['user'] as Map)['id'], 'u_1');
  });

  test('endpoints de auth (wallet, google, contraseña, email)', () async {
    final calls = <String>[];
    final api = _client((req) async {
      calls.add('${req.method} ${req.url.path}');
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    await api.authConfig();
    await api.walletNonce('ADDR');
    await api.walletVerify('ADDR', 'n1', 'sig1');
    await api.googleAuth('gtoken');
    await api.register('a@b.com', 'clave-segura-1', 'Ana');
    await api.login('a@b.com', 'clave-segura-1');
    await api.emailStart('a@b.com');
    await api.emailVerify('a@b.com', '123456');
    expect(calls, [
      'GET /api/auth/config',
      'POST /api/auth/wallet/nonce',
      'POST /api/auth/wallet/verify',
      'POST /api/auth/google',
      'POST /api/auth/register',
      'POST /api/auth/login',
      'POST /api/auth/email/start',
      'POST /api/auth/email/verify',
    ]);
  });

  test('endpoints de botes, cobros, gastos y cierre', () async {
    final calls = <String>[];
    final api = _client((req) async {
      calls.add('${req.method} ${req.url.path}');
      return http.Response(jsonEncode({'ok': true}), 200);
    })..token = 'tok';

    await api.publicGroup('TULUM7');
    await api.createGroup({'name': 'Viaje'});
    await api.joinGroup('TULUM7');
    await api.vault('TULUM7');
    await api.depositPrepare('TULUM7');
    await api.depositLink('TULUM7');
    await api.depositConfirm('TULUM7', 'ref1', signature: 'sig1');
    await api.depositCustodial('TULUM7');
    await api.cancel('TULUM7', userId: 'u_2');
    await api.createPoll('TULUM7', 'Q?', ['A', 'B']);
    await api.vote('TULUM7', 'p_1', 0);
    await api.closePoll('TULUM7', 'p_1');
    await api.addExpense('TULUM7', {'desc': 'Hotel', 'amount': 50});
    await api.voteExpense('TULUM7', 'e_1', true);
    await api.openCheckIn('TULUM7');
    await api.checkIn('TULUM7', all: true);
    await api.settle('TULUM7');
    await api.faucet('USDC');

    expect(calls, [
      'GET /api/public/groups/TULUM7',
      'POST /api/groups',
      'POST /api/groups/TULUM7/join',
      'GET /api/groups/TULUM7/vault',
      'POST /api/groups/TULUM7/deposit/prepare',
      'POST /api/groups/TULUM7/deposit/link',
      'POST /api/groups/TULUM7/deposit/confirm',
      'POST /api/groups/TULUM7/deposit/custodial',
      'POST /api/groups/TULUM7/cancel',
      'POST /api/groups/TULUM7/polls',
      'POST /api/groups/TULUM7/polls/p_1/vote',
      'POST /api/groups/TULUM7/polls/p_1/close',
      'POST /api/groups/TULUM7/expenses',
      'POST /api/groups/TULUM7/expenses/e_1/vote',
      'POST /api/groups/TULUM7/checkin/open',
      'POST /api/groups/TULUM7/checkin',
      'POST /api/groups/TULUM7/settle',
      'POST /api/me/faucet',
    ]);
  });
}
