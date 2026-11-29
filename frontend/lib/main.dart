import 'dart:async';

import 'package:flutter/material.dart';

import 'auth.dart';
import 'backend_ui.dart';
import 'home.dart';
import 'store.dart';
import 'theme.dart';

export 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  // Con sesión guardada la app abre al instante con la última copia de datos.
  await store.restoreSession();
  store
    ..checkBackend()
    ..initSolana();
  runApp(SplitYieldApp(store: store));
}

class SplitYieldApp extends StatefulWidget {
  final AppStore store;
  const SplitYieldApp({super.key, required this.store});

  @override
  State<SplitYieldApp> createState() => _SplitYieldAppState();
}

class _SplitYieldAppState extends State<SplitYieldApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final StreamSubscription<String> _sub;

  @override
  void initState() {
    super.initState();
    // Avisos de fondo (errores de red, pagos en cola, sesión expirada) desde cualquier pantalla.
    _sub = widget.store.messages.listen((m) {
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(m)));
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Store(
      store: widget.store,
      child: MaterialApp(
        title: 'SplitYield — Botes grupales que rinden',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messenger,
        scrollBehavior: const AppScrollBehavior(),
        theme: buildAppTheme(),
        home: const Gate(),
      ),
    );
  }
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: !s.bootDone && !s.loggedIn
          ? const BootScreen(key: ValueKey('boot'))
          : !s.loggedIn
          ? const Onboarding()
          : !s.onboarded
          ? const WalletSetup()
          : const HomeShell(),
    );
  }
}
