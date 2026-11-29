import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pernil/home.dart';
import 'package:pernil/l10n.dart';
import 'package:pernil/main.dart';
import 'package:pernil/store.dart';

void main() {
  setUp(() => L10n.current = AppLang.es);
  test('reparto: multas y rendimiento van a los asistentes', () {
    final s = AppStore()
      ..login('Correo')
      ..finishProfile('Ana');
    final g = s.groups.first; // Tulum: 4 pagaron (incluido yo), 1 invitado, cuota 100, multa 50%
    g.yieldEarned = 10;
    final b0 = s.balance;
    s.cancel(g, g.members[1].id); // Ana cancela: deja 50
    expect(g.penalties, 50);
    expect(s.addExpense(g, 'x', 0, 'Otro'), isNotNull); // monto inválido
    expect(s.addExpense(g, 'Demasiado caro', 9999, 'Otro'), isNotNull); // supera bote
    s.openCheckIn(g);
    s.checkIn(g, AppStore.me);
    s.checkIn(g, g.members[2].id);
    final r = s.closeAndSettle(g); // Marco no hizo check-in → cancela también
    expect(r.attendees, 2);
    expect(r.flakers, 2);
    expect(r.pool, 2 * 100 + 2 * 50 + 10);
    expect(r.perAttendee, 155);
    expect(s.balance, b0 + 155);
    // Idempotencia al cerrar dos veces
    final r2 = s.closeAndSettle(g);
    expect(r2.perAttendee, 155);
    s.dispose();
  });

  test('guardas de negocio: closeAndSettle sin asistentes y logout limpio', () {
    final s = AppStore()..enterDemo();
    final g = s.groups.first;
    // Sin check-in no liquida
    s.closeAndSettle(g);
    expect(g.settled, isNull);
    // Join inválido rechazado
    expect(s.joinByCode('ABC'), isNull);
    expect(s.joinByCode('SOF 26'), isNull);
    // Crear grupo con payNow fondea de inmediato
    final balBefore = s.balance;
    final created = s.createGroup(
      name: 'Cena',
      kind: 'cena',
      quota: 50,
      penalty: 0.5,
      protocol: 'Kamino',
      date: DateTime.now().add(const Duration(days: 10)),
      invite: const ['Ana'],
      payNow: true,
    );
    expect(created.vault, 50);
    expect(s.balance, balBefore - 50);
    // Logout limpia todo
    s.logout();
    expect(s.loggedIn, isFalse);
    expect(s.groups, isEmpty);
    expect(s.balance, 0);
    s.dispose();
  });

  testWidgets('sin servidor, Google no inicia una sesión falsa; la demo sí entra al home', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = AppStore();
    await t.pumpWidget(PernilApp(store: store));
    await t.tap(find.text('Continuar con Google'));
    await t.pump(const Duration(milliseconds: 300));
    expect(store.loggedIn, isFalse);
    expect(find.text('Conectar wallet'), findsOneWidget);
    await t.tap(find.text('Probar demo'));
    await t.pump(const Duration(milliseconds: 500));
    expect(store.live, isFalse);
    expect(find.text('Tus botes'), findsOneWidget);
    expect(find.text('Viaje a Tulum'), findsOneWidget);
    expect(t.takeException(), isNull);
    store.dispose();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('desktop 1440x900: demo 1-clic y vista dividida del bote sin overflows', (t) async {
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = AppStore();
    await t.pumpWidget(PernilApp(store: store));
    await t.tap(find.text('Probar demo'));
    await t.pumpAndSettle();
    expect(find.text('PATRIMONIO TOTAL'), findsOneWidget);
    expect(find.text('Viaje a Tulum'), findsOneWidget);
    await t.tap(find.text('Viaje a Tulum'));
    await t.pumpAndSettle();
    expect(find.text('Escudo anti-cancelación'), findsOneWidget);
    expect(find.text('Votaciones rápidas (Pollar)'), findsOneWidget);
    expect(t.takeException(), isNull);
    store.dispose();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('móvil 390x844 con textScale 1.2: abrir GroupScreen y sus 4 pestañas sin overflows', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = AppStore()..enterDemo();
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.2)),
        child: PernilApp(store: store),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(GroupCard).first);
    await t.pumpAndSettle();
    await t.tap(find.byType(GroupCard).first);
    await t.pumpAndSettle();
    for (final tab in ['Votar', 'Gastos', 'Cierre']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
    }
    expect(t.takeException(), isNull);
    store.dispose();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('pantalla de correo: alterna entre iniciar sesión y crear cuenta con validación', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = AppStore();
    await t.pumpWidget(PernilApp(store: store));
    await t.tap(find.text('Continuar con correo'));
    await t.pumpAndSettle();
    expect(find.text('Bienvenido de vuelta'), findsOneWidget);
    await t.tap(find.text('Crear cuenta'));
    await t.pumpAndSettle();
    expect(find.text('Crea tu cuenta'), findsOneWidget);
    // Enviar vacío muestra validación de nombre
    await t.tap(find.widgetWithText(FilledButton, 'Crear cuenta'));
    await t.pump();
    expect(find.text('Escribe tu nombre'), findsOneWidget);
    expect(t.takeException(), isNull);
    store.dispose();
    await t.pumpWidget(const SizedBox());
  });
}
