import 'package:flutter/material.dart';

import 'auth.dart';
import 'backend_ui.dart';
import 'home.dart';
import 'store.dart';
import 'theme.dart';

export 'theme.dart';

void main() {
  final store = AppStore()
    ..checkBackend()
    ..initSolana();
  runApp(SplitYieldApp(store: store));
}

class SplitYieldApp extends StatelessWidget {
  final AppStore store;
  const SplitYieldApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return Store(
      store: store,
      child: MaterialApp(
        title: 'SplitYield — Botes grupales que rinden',
        debugShowCheckedModeBanner: false,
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
      child: !s.bootDone
          ? const BootScreen(key: ValueKey('boot'))
          : !s.loggedIn
          ? const Onboarding()
          : !s.onboarded
          ? const WalletSetup()
          : const HomeShell(),
    );
  }
}
