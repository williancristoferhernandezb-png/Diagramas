import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'solana_web.dart';
import 'store.dart';
import 'theme.dart';

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _pc = PageController();
  int _page = 0;
  Timer? _auto;
  String? _busyAuth; // 'wallet' | 'google'
  bool _preloadedGoogle = false;

  static List<({String title, String desc, String tag})> get _slides => [
    (
      title: L10n.t('Decidan sin chats eternos', 'Decide without endless chats'),
      desc: L10n.t(
        'Votaciones de un toque para elegir destino, fecha y lugar sin perderse en hilos infinitos.',
        'One-tap polls to pick destination, date, and spot without getting lost in endless threads.',
      ),
      tag: L10n.t('Consenso en 1 toque', '1-tap consensus'),
    ),
    (
      title: L10n.t('El bote rinde solo', 'The pot earns on its own'),
      desc: L10n.t(
        'Los aportes en USDC generan ~6.5–7.8% anual en Lulo o Kamino mientras llega la fecha.',
        'USDC deposits earn ~6.5–7.8% APY on Lulo or Kamino until the trip date.',
      ),
      tag: L10n.t('Rendimiento on-chain', 'On-chain yield'),
    ),
    (
      title: L10n.t('Cero plantones', 'Zero no-shows'),
      desc: L10n.t(
        'Cada quien bloquea una garantía. Quien cancela deja parte de su aporte para quienes sí van.',
        'Everyone locks a deposit. Anyone who cancels leaves part of it for those who show up.',
      ),
      tag: L10n.t('Escudo anti-cancelación', 'Anti-flake shield'),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _restartAuto();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Store.of(context);
    if (!_preloadedGoogle && s.googleClientId != null) {
      _preloadedGoogle = true;
      SolanaWeb.googlePreload();
    }
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pc.dispose();
    super.dispose();
  }

  // Avance automático suave; se reinicia cada vez que la persona interactúa.
  void _restartAuto() {
    _auto?.cancel();
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pc.hasClients) return;
      _pc.animateToPage((_page + 1) % _slides.length, duration: const Duration(milliseconds: 520), curve: Curves.easeInOutCubic);
    });
  }

  void _goTo(int index) {
    _restartAuto();
    _pc.animateToPage(index.clamp(0, _slides.length - 1), duration: motionBase, curve: motionCurve);
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 920;

    return Scaffold(
      body: AmbientGlow(
        intensity: 1.2,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1080 : 460),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 20, vertical: 16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
                    child: wide
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _topBar(s, wide: true),
                              const SizedBox(height: 48),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(flex: 11, child: _showcasePane(compact: false)),
                                  const SizedBox(width: 56),
                                  Expanded(flex: 8, child: _authCard(s)),
                                ],
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _topBar(s, wide: false),
                              const SizedBox(height: 20),
                              _showcasePane(compact: true),
                              const SizedBox(height: 24),
                              _authButtons(s),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(AppStore s, {required bool wide}) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: BrandLockup(size: wide ? 28 : 24),
        ),
      ),
      const SizedBox(width: 6),
      if (wide) ...[const NetworkPill(label: 'Solana Devnet'), const SizedBox(width: 10)],
      LangToggle(onChanged: () {}, onSelect: (l) => s.setLang(l)),
      const SizedBox(width: 6),
      _GlassChipButton(icon: Icons.play_arrow_rounded, label: L10n.t('Probar demo', 'Try demo'), onTap: s.enterDemo),
    ],
  );

  Widget _showcasePane({required bool compact}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (!compact) ...[
          Text(
            L10n.t('Planes en grupo\nque rinden en Solana.', 'Group plans\nthat earn on Solana.'),
            style: const TextStyle(fontFamily: fontDisplay, fontSize: 52, fontWeight: FontWeight.w700, height: 1.04, letterSpacing: -2.0),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 520,
            child: Text(
              L10n.t(
                'Voten juntos, aseguren la asistencia con una garantía compartida y dejen que el bote genere rendimiento hasta el día del plan.',
                'Vote together, lock attendance with a shared deposit, and let the pot earn yield until the plan day.',
              ),
              style: const TextStyle(color: textSecondary, fontSize: 16.5, height: 1.5, letterSpacing: -0.2),
            ),
          ),
          const SizedBox(height: 32),
        ],
        Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(
            gradient: heroCardGradient,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: borderSubtle),
          ),
          child: Column(
            children: [
              SizedBox(
                height: compact ? 300 : 290,
                child: NotificationListener<ScrollStartNotification>(
                  onNotification: (n) {
                    if (n.dragDetails != null) _restartAuto();
                    return false;
                  },
                  child: PageView.builder(
                    controller: _pc,
                    itemCount: _slides.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => _slideBody(i),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _PageDots(count: _slides.length, index: _page, onTap: _goTo),
            ],
          ),
        ),
      ],
    );
  }

  Widget _slideBody(int i) {
    final sl = _slides[i];
    const tagColors = [accentPrimary, solGreen, statusWarn];
    return Center(
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 132,
              child: Center(child: _SlideGraphic(index: i)),
            ),
            const SizedBox(height: 18),
            Pill(sl.tag, tagColors[i]),
            const SizedBox(height: 10),
            Text(
              sl.title,
              style: const TextStyle(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                sl.desc,
                style: const TextStyle(color: textSecondary, fontSize: 14, height: 1.45, letterSpacing: -0.1),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _authCard(AppStore s) => Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: surface1.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: borderSubtle),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 40, offset: const Offset(0, 20))],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          L10n.t('Empieza en segundos', 'Start in seconds'),
          style: const TextStyle(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
        ),
        const SizedBox(height: 6),
        Text(
          L10n.t('Conecta tu wallet o crea una cuenta sin frases semilla.', 'Connect your wallet or sign up with no seed phrases.'),
          style: const TextStyle(color: textSecondary, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 24),
        _authButtons(s),
      ],
    ),
  );

  Widget _authButtons(AppStore s) {
    final busy = _busyAuth != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s.pendingInviteCode != null) ...[_InviteBanner(code: s.pendingInviteCode!), const SizedBox(height: 14)],
        // CTA principal: wallet Solana (Phantom, Solflare, Backpack).
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            icon: _busyAuth == 'wallet'
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                : const Icon(Icons.account_balance_wallet_rounded, size: 19),
            label: Text(_busyAuth == 'wallet' ? L10n.t('Conectando wallet…', 'Connecting wallet…') : L10n.t('Conectar wallet', 'Connect wallet')),
            onPressed: busy ? null : () => _connectWallet(s),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.mail_outline_rounded, size: 19),
            label: Text(L10n.t('Continuar con correo', 'Continue with email')),
            onPressed: busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PasswordAuth())),
          ),
        ),
        // Google solo aparece si el servidor lo tiene configurado (un botón que siempre falla confunde).
        if (s.googleLoginVisible) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
              onPressed: busy ? null : () => _connectGoogle(s),
              icon: _busyAuth == 'google'
                  ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: textPrimary))
                  : const GoogleGMark(size: 17),
              label: Text(_busyAuth == 'google' ? L10n.t('Conectando con Google…', 'Connecting with Google…') : L10n.t('Continuar con Google', 'Continue with Google')),
            ),
          ),
        ],
        if (s.backendStatus == BackendStatus.offline) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: statusWarn.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: statusWarn.withValues(alpha: 0.22)),
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_off_rounded, size: 15, color: statusWarn),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    L10n.t('Servidor desconectado · Puedes usar «Probar demo» en modo local', 'Server offline · Use «Try demo» in local mode'),
                    style: const TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 28), padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: () => s.checkBackend(),
                  child: Text(L10n.t('Reintentar', 'Retry'), style: const TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SolanaMark(size: 11, mono: true),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                L10n.t('Sin frases semilla  ·  Gas \$0  ·  Sobre Solana', 'No seed phrases  ·  \$0 Gas  ·  Built on Solana'),
                style: const TextStyle(color: textMuted, fontSize: 12, letterSpacing: -0.05),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _connectGoogle(AppStore s) async {
    // Si el servidor está en línea pero aún no se descargó authConfig, intentamos cargarlo.
    if (s.backendStatus == BackendStatus.online && s.authConfig == null) {
      setState(() => _busyAuth = 'google');
      await s.loadAuthConfig();
      if (!mounted) return;
      setState(() => _busyAuth = null);
    }

    if (s.googleClientId != null) {
      setState(() => _busyAuth = 'google');
      final err = await s.signInWithGoogle();
      if (!mounted) return;
      setState(() => _busyAuth = null);
      if (err != null) snack(context, err);
      return;
    }

    if (s.backendStatus == BackendStatus.online) {
      snack(context, L10n.t('El inicio con Google no está configurado en el servidor. Usa tu wallet o tu correo.', 'Google sign-in is not configured on the server. Use your wallet or email.'));
      return;
    }
    // Sin servidor no hay sesión real: nunca se entra a una cuenta local haciéndose pasar por Google.
    snack(context, _wakingMessage);
    s.checkBackend();
  }

  Future<void> _connectWallet(AppStore s) async {
    setState(() => _busyAuth = 'wallet');
    final err = await s.signInWithWallet();
    if (!mounted) return;
    setState(() => _busyAuth = null);

    if (err == 'NO_WALLET') {
      final det = SolanaWeb.detect();
      final isMobile = det['isMobile'] == true;
      final phantomUrl = (det['phantomUrl'] as String?) ?? '';
      final solflareUrl = (det['solflareUrl'] as String?) ?? '';
      final currentUrl = (det['currentUrl'] as String?) ?? '';

      showAdaptiveModal(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: isMobile
              ? [
                  ModalHeader(
                    title: L10n.t('Abre Pernil en tu wallet', 'Open Pernil in your wallet'),
                    subtitle: L10n.t(
                      'Safari y los navegadores móviles no permiten extensiones. Abre este enlace dentro del navegador de tu app Phantom o Solflare.',
                      'Safari and mobile browsers do not support extensions. Open this link inside your Phantom or Solflare app browser.',
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (phantomUrl.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(L10n.t('Abrir en Phantom', 'Open in Phantom')),
                        onPressed: () {
                          Navigator.pop(ctx);
                          SolanaWeb.openDeepLink(phantomUrl);
                        },
                      ),
                    ),
                  if (solflareUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(L10n.t('Abrir en Solflare', 'Open in Solflare')),
                        onPressed: () {
                          Navigator.pop(ctx);
                          SolanaWeb.openDeepLink(solflareUrl);
                        },
                      ),
                    ),
                  ],
                  if (currentUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: Text(L10n.t('Copiar enlace para pegar en Phantom', 'Copy link to paste in Phantom')),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: currentUrl));
                          Navigator.pop(ctx);
                          snack(context, L10n.t('Enlace copiado · pégalo en el buscador dentro de Phantom', 'Link copied · paste it in Phantom\'s browser'));
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    L10n.t(
                      'En Phantom activa Modo Testnet → Solana Devnet en Ajustes → Desarrollador. También puedes continuar con tu correo sin salir de Safari.',
                      'In Phantom, enable Testnet Mode → Solana Devnet in Settings → Developer. You can also continue with email without leaving Safari.',
                    ),
                    style: const TextStyle(color: textSecondary, fontSize: 12.5, height: 1.4),
                  ),
                ]
              : [
                  ModalHeader(
                    title: L10n.t('No encontramos una wallet', 'No wallet found'),
                    subtitle: L10n.t('Necesitas una extensión de Solana en este navegador.', 'You need a Solana wallet extension in this browser.'),
                  ),
                  const SizedBox(height: 18),
                  for (final (i, step) in [
                    L10n.t('Instala Phantom, Solflare o Backpack', 'Install Phantom, Solflare, or Backpack'),
                    L10n.t('Crea o importa una wallet', 'Create or import a wallet'),
                    L10n.t('Cambia la red a Devnet en ajustes', 'Switch network to Devnet in settings'),
                    L10n.t('Recarga esta página', 'Reload this page'),
                  ].indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: surface2,
                              shape: BoxShape.circle,
                              border: Border.all(color: borderSubtle),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: textSecondary),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(step, style: const TextStyle(fontSize: 15, letterSpacing: -0.15))),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(L10n.t('Entendido', 'Got it'))),
                  ),
                ],
        ),
      );
      return;
    }

    if (err == null) {
      final short = s.wallet.length >= 8 ? '${s.wallet.substring(0, 4)}…${s.wallet.substring(s.wallet.length - 4)}' : s.wallet;
      snack(context, L10n.t('${s.walletProvider ?? 'Wallet'} conectada · $short', '${s.walletProvider ?? 'Wallet'} connected · $short'));
    } else {
      snack(context, err);
    }
  }
}

/// Botón compacto de vidrio para la barra superior.
class _GlassChipButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _GlassChipButton({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
    ),
    onPressed: onTap,
    icon: Icon(icon, size: 17),
    label: Text(label),
  );
}

/// Indicador de página: el activo se estira y toma el gradiente de Solana.
class _PageDots extends StatelessWidget {
  final int count, index;
  final ValueChanged<int> onTap;
  const _PageDots({required this.count, required this.index, required this.onTap});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < count; i++)
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
              child: AnimatedContainer(
                duration: motionBase,
                curve: motionCurve,
                height: 6,
                width: i == index ? 22 : 6,
                decoration: BoxDecoration(
                  gradient: i == index ? solanaGradient : null,
                  color: i == index ? null : borderStrong,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _SlideGraphic extends StatelessWidget {
  final int index;
  const _SlideGraphic({required this.index});

  @override
  Widget build(BuildContext context) {
    if (index == 0) {
      return Container(
        width: 250,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bgCanvas.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderSubtle),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [_bar('Tulum · Airbnb cenote', 0.75, true), const SizedBox(height: 7), _bar('Medellín · Poblado', 0.25, false)],
        ),
      );
    }
    if (index == 1) {
      return Container(
        width: 250,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: bgCanvas.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text(
                  '\$401.84',
                  style: TextStyle(
                    fontFamily: fontDisplay,
                    fontWeight: FontWeight.w700,
                    fontSize: 22,
                    letterSpacing: -0.6,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'USDC',
                  style: TextStyle(color: textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Pill('+6.5%', solGreen, icon: Icons.arrow_upward_rounded),
              ],
            ),
            const SizedBox(height: 10),
            const SizedBox(
              height: 44,
              width: double.infinity,
              child: CustomPaint(painter: _SparklinePainter()),
            ),
          ],
        ),
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [statusWarn.withValues(alpha: 0.22), statusWarn.withValues(alpha: 0)]),
          ),
        ),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: statusWarn.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: statusWarn.withValues(alpha: 0.3)),
          ),
          child: const Icon(Icons.shield_rounded, color: statusWarn, size: 34),
        ),
      ],
    );
  }

  Widget _bar(String label, double frac, bool selected) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: Stack(
      children: [
        Container(height: 34, color: surface2),
        FractionallySizedBox(
          widthFactor: frac,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              gradient: selected ? LinearGradient(colors: [solPurple.withValues(alpha: 0.55), solGreen.withValues(alpha: 0.45)]) : null,
              color: selected ? null : Colors.white.withValues(alpha: 0.07),
            ),
          ),
        ),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                if (selected) ...[const Icon(Icons.check_circle_rounded, size: 15, color: Colors.white), const SizedBox(width: 6)],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
                  ),
                ),
                Text(
                  '${(frac * 100).round()}%',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Curva de rendimiento decorativa con trazo en gradiente y relleno tenue.
class _SparklinePainter extends CustomPainter {
  const _SparklinePainter();
  static const _pts = [0.20, 0.26, 0.22, 0.34, 0.38, 0.35, 0.48, 0.52, 0.50, 0.63, 0.70, 0.68, 0.80, 0.88];
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path();
    for (var i = 0; i < _pts.length; i++) {
      final x = s.width * i / (_pts.length - 1);
      final y = s.height * (1 - _pts[i]);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final px = s.width * (i - 1) / (_pts.length - 1);
        final py = s.height * (1 - _pts[i - 1]);
        path.cubicTo((px + x) / 2, py, (px + x) / 2, y, x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          colors: [solGreen.withValues(alpha: 0.22), solGreen.withValues(alpha: 0)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Offset.zero & s),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(colors: [solPurple, solGreen]).createShader(Offset.zero & s),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------- Email OTP Login ----------

class EmailLogin extends StatefulWidget {
  const EmailLogin({super.key});
  @override
  State<EmailLogin> createState() => _EmailLoginState();
}

class _EmailLoginState extends State<EmailLogin> {
  final _mail = TextEditingController(), _otp = TextEditingController();
  bool _sent = false, _busy = false;
  String? _err;
  String? _devCode;
  int _resendSec = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _mail.dispose();
    _otp.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSec = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_resendSec <= 1) {
        t.cancel();
        setState(() => _resendSec = 0);
      } else {
        setState(() => _resendSec--);
      }
    });
  }

  Future<void> _sendCode(AppStore s) async {
    final mail = _mail.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) {
      return setState(() => _err = L10n.t('Ingresa un correo válido', 'Enter a valid email'));
    }
    if (s.backendStatus == BackendStatus.online && s.authConfig == null) {
      setState(() => _busy = true);
      await s.loadAuthConfig();
      if (!mounted) return;
    }
    if (s.backendStatus == BackendStatus.online && !s.emailLoginEnabled) {
      return setState(() {
        _busy = false;
        _err = L10n.t('El inicio con correo no está configurado en el servidor. Usa Wallet, Google o «Probar demo».', 'Email login is not configured on the server. Use Wallet, Google, or «Try demo».');
      });
    }

    if (s.backendStatus != BackendStatus.online) {
      // Sin servidor no se puede enviar un código real: se avisa y se reintenta la conexión.
      s.checkBackend();
      return setState(() {
        _busy = false;
        _err = _wakingMessage;
      });
    }

    setState(() {
      _busy = true;
      _err = null;
    });

    {
      final res = await s.startEmailLogin(mail);
      if (!mounted) return;
      if (res['error'] != null) {
        return setState(() {
          _busy = false;
          _err = res['error'];
        });
      }
      setState(() {
        _busy = false;
        _sent = true;
        _devCode = res['devCode'];
        _err = null;
      });
      _startCooldown();
    }
  }

  Future<void> _next() async {
    final s = Store.of(context);
    if (!_sent) {
      await _sendCode(s);
      return;
    }
    if (_otp.text.length != 6) return setState(() => _err = L10n.t('Ingresa los 6 dígitos del código', 'Enter the 6-digit code'));

    setState(() {
      _busy = true;
      _err = null;
    });
    final err = await s.verifyEmailLogin(_mail.text.trim(), _otp.text.trim());
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _err = err;
      });
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final liveEmail = s.backendStatus == BackendStatus.online && s.emailLoginEnabled;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('Acceso por correo', 'Email sign-in'))),
      body: AmbientGlow(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: surface1,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: borderStrong),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey(_sent),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_sent)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActionChip(
                              avatar: const Icon(Icons.arrow_back_rounded, size: 15),
                              label: Text(_mail.text.trim()),
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                      _sent = false;
                                      _otp.clear();
                                      _devCode = null;
                                      _err = null;
                                    }),
                            ),
                          ),
                        Text(
                          _sent ? L10n.t('Revisa tu correo', 'Check your email') : L10n.t('¿Cuál es tu correo?', 'What\'s your email?'),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _sent
                              ? (liveEmail
                                    ? (_devCode != null
                                          ? L10n.t('Modo prueba activo: usa el código $_devCode.', 'Test mode active: use code $_devCode.')
                                          : L10n.t('Te enviamos un código de 6 dígitos a ${_mail.text.trim()}.', 'We sent a 6-digit code to ${_mail.text.trim()}.'))
                                    : L10n.t('Te enviamos un código de 6 dígitos. (Demo: ingresa cualquier número)', 'We sent a 6-digit code. (Demo: enter any number)'))
                              : L10n.t('Te enviaremos un código único. Sin contraseñas que recordar.', 'We\'ll send you a one-time code. No passwords to remember.'),
                          style: const TextStyle(color: textSecondary, fontSize: 13.5),
                        ),
                        const SizedBox(height: 20),
                        if (!_sent) ...[
                          TextField(
                            controller: _mail,
                            autofocus: true,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              hintText: L10n.t('nombre@correo.com', 'name@email.com'),
                              errorText: _err,
                              prefixIcon: const Icon(Icons.mail_outline_rounded),
                            ),
                            onChanged: (_) {
                              if (_err != null) setState(() => _err = null);
                            },
                            onSubmitted: (_) => _next(),
                          ),
                        ] else ...[
                          _OtpBoxes(
                            controller: _otp,
                            onChanged: (v) {
                              if (_err != null) setState(() => _err = null);
                              if (v.length == 6) _next();
                            },
                          ),
                          if (_err != null) ...[const SizedBox(height: 8), Text(_err!, style: const TextStyle(color: statusDanger, fontSize: 12.5))],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (!liveEmail)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () {
                                          _otp.text = '482910';
                                          _next();
                                        },
                                  child: Text(L10n.t('Usar código demo', 'Use demo code'), style: const TextStyle(color: accentPrimary)),
                                )
                              else if (_devCode != null)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () {
                                          _otp.text = _devCode!;
                                          _next();
                                        },
                                  child: Text(L10n.t('Usar $_devCode', 'Use $_devCode'), style: const TextStyle(color: yieldMint)),
                                ),
                              const Spacer(),
                              TextButton(
                                onPressed: _resendSec == 0 && !_busy ? () => _sendCode(s) : null,
                                child: Text(_resendSec == 0 ? L10n.t('Reenviar', 'Resend') : L10n.t('Reenviar (${_resendSec}s)', 'Resend (${_resendSec}s)')),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _busy ? null : _next,
                            child: _busy
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(_sent ? L10n.t('Verificar código', 'Verify code') : L10n.t('Enviar código', 'Send code')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OtpBoxes extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _OtpBoxes({required this.controller, required this.onChanged});

  @override
  State<_OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<_OtpBoxes> {
  // Campo visible y real: funciona con teclado, pegar, lectores de pantalla y el
  // autocompletado de códigos de iOS/Android (un TextField invisible no recibía foco en la web).
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      onChanged: widget.onChanged,
      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 14, fontFeatures: [FontFeature.tabularFigures()]),
      decoration: const InputDecoration(
        hintText: '000000',
        hintStyle: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 14, color: textMuted),
        contentPadding: EdgeInsets.symmetric(vertical: 16),
        semanticCounterText: '',
        labelText: null,
      ),
    );
  }
}

// ---------- Wallet Setup & Profile ----------

class WalletSetup extends StatefulWidget {
  const WalletSetup({super.key});
  @override
  State<WalletSetup> createState() => _WalletSetupState();
}

class _WalletSetupState extends State<WalletSetup> {
  int _step = 0;
  bool _saving = false;
  String? _nameErr;
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = Store.of(context);
      if (s.email.contains('@') && !s.email.startsWith('alex@')) {
        final guess = s.email.split('@').first;
        if (guess.isNotEmpty) _name.text = '${guess[0].toUpperCase()}${guess.substring(1)}';
      }
      // Se arranca tras el primer frame: leer Store en initState no está permitido.
      _run();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit(AppStore s) async {
    if (!s.live) {
      s.finishProfile(_name.text);
      return;
    }
    setState(() {
      _saving = true;
      _nameErr = null;
    });
    final err = await s.saveName(_name.text);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _nameErr = err;
      });
    }
  }

  Future<void> _run() async {
    final s = Store.of(context);
    for (var i = 1; i <= 4; i++) {
      await Future.delayed(Duration(milliseconds: s.walletConnected ? 420 : 340));
      if (!mounted) return;
      setState(() => _step = i);
      if (i == 2 && s.walletConnected) {
        await s.refreshWalletBalance();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final steps = s.walletConnected
        ? [
            L10n.t('Conectando con ${s.walletProvider ?? s.authMethod}', 'Connecting to ${s.walletProvider ?? s.authMethod}'),
            L10n.t('Verificando balance en Solana Devnet', 'Checking balance on Solana Devnet'),
            L10n.t('Activando firmas y bóveda on-chain', 'Enabling signatures & on-chain vault'),
            L10n.t('Sincronizando sesión (${s.solBalance.toStringAsFixed(4)} SOL)', 'Syncing session (${s.solBalance.toStringAsFixed(4)} SOL)'),
          ]
        : [
            L10n.t('Creando tu cuenta segura', 'Creating your secure account'),
            L10n.t('Protegiendo acceso con ${s.authMethod}', 'Securing access with ${s.authMethod}'),
            L10n.t('Activando transferencias con Gas \$0', 'Enabling \$0-gas transfers'),
            L10n.t('Conectando dólares digitales (USDC)', 'Connecting digital dollars (USDC)'),
          ];
    final done = _step >= steps.length;

    return Scaffold(
      body: AmbientGlow(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: surface1,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: borderStrong),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              done ? L10n.t('Tu cuenta está lista', 'Your account is ready') : L10n.t('Preparando tu cuenta…', 'Setting up your account…'),
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                            ),
                          ),
                          if (!done)
                            TextButton(
                              onPressed: () => setState(() => _step = steps.length),
                              child: Text(L10n.t('Saltar', 'Skip'), style: const TextStyle(color: accentPrimary)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(L10n.t('Acceso activado con ${s.authMethod}', 'Signed in with ${s.authMethod}'), style: const TextStyle(color: textSecondary, fontSize: 13)),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(minimumSize: const Size(0, 30), padding: const EdgeInsets.symmetric(horizontal: 8)),
                            onPressed: s.logout,
                            child: Text(L10n.t('Cambiar método', 'Switch method'), style: const TextStyle(fontSize: 13)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      for (var i = 0; i < steps.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              i < _step
                                  ? const Icon(Icons.check_circle_rounded, color: yieldMint, size: 20)
                                  : i == _step
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: accentPrimary))
                                  : const Icon(Icons.circle_outlined, color: textMuted, size: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  steps[i],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: i <= _step ? FontWeight.w600 : FontWeight.w400,
                                    color: i <= _step ? textPrimary : textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        child: !done
                            ? const SizedBox.shrink()
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 16),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: surface2,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: borderSubtle),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.account_balance_wallet_outlined, color: yieldMint),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                s.wallet.length >= 12
                                                    ? '${s.wallet.substring(0, 6)}…${s.wallet.substring(s.wallet.length - 6)}'
                                                    : s.wallet,
                                                style: monoStyle.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                                              ),
                                              Text(
                                                s.custodial
                                                    ? L10n.t('Wallet gestionada por Pernil · Solana Devnet', 'Wallet managed by Pernil · Solana Devnet')
                                                    : L10n.t('Solo tú controlas tus fondos · Solana Devnet', 'Only you control your funds · Solana Devnet'),
                                                style: const TextStyle(color: textSecondary, fontSize: 11.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: L10n.t('Copiar dirección', 'Copy address'),
                                          icon: const Icon(Icons.copy_rounded, size: 18, color: textSecondary),
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: s.wallet));
                                            snack(context, L10n.t('Dirección copiada al portapapeles', 'Address copied to clipboard'));
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(L10n.t('¿Cómo te llamas?', 'What\'s your name?'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _name,
                                    textInputAction: TextInputAction.done,
                                    decoration: InputDecoration(
                                      hintText: L10n.t('Tu nombre o apodo (ej. Alex)', 'Your name or nickname (e.g. Alex)'),
                                      errorText: _nameErr,
                                      prefixIcon: const Icon(Icons.person_outline_rounded),
                                    ),
                                    onChanged: (_) {
                                      if (_nameErr != null) setState(() => _nameErr = null);
                                    },
                                    onSubmitted: (_) => _saving ? null : _submit(s),
                                  ),
                                  const SizedBox(height: 18),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      onPressed: _saving ? null : () => _submit(s),
                                      child: _saving
                                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                                          : Text(L10n.t('Empezar', 'Get started')),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String get _wakingMessage => L10n.t(
  'El servidor está despertando (puede tardar hasta un minuto). Intenta de nuevo en unos segundos.',
  'The server is waking up (may take up to a minute). Try again in a few seconds.',
);

/// Invitación de un enlace /b/CÓDIGO: muestra a qué bote te invitaron antes de iniciar sesión.
/// Al entrar, HomeShell te une automáticamente.
class _InviteBanner extends StatefulWidget {
  final String code;
  const _InviteBanner({required this.code});
  @override
  State<_InviteBanner> createState() => _InviteBannerState();
}

class _InviteBannerState extends State<_InviteBanner> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && _data == null && _error == null) _load();
  }

  Future<void> _load() async {
    final s = Store.of(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await s.previewLive(widget.code);
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e is String ? e : s.errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: solPurple.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: solPurple.withValues(alpha: 0.35)),
      ),
      child: _loading
          ? Row(
              children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: textSecondary)),
                const SizedBox(width: 12),
                Expanded(child: Text(L10n.t('Cargando tu invitación…', 'Loading your invite…'), style: const TextStyle(color: textSecondary, fontSize: 13.5))),
              ],
            )
          : d == null
          ? Row(
              children: [
                const Icon(Icons.link_off_rounded, color: statusWarn, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(_error ?? L10n.t('No pudimos abrir la invitación', 'Could not open invite'), style: const TextStyle(color: textSecondary, fontSize: 13))),
                TextButton(onPressed: _load, child: Text(L10n.t('Reintentar', 'Retry'))),
              ],
            )
          : Row(
              children: [
                GroupGlyph((d['kind'] as String?) ?? 'viaje', size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (d['creatorName'] as String?)?.isNotEmpty == true ? L10n.t('${d['creatorName']} te invitó a', '${d['creatorName']} invited you to') : L10n.t('Te invitaron a', 'You were invited to'),
                        style: const TextStyle(color: textSecondary, fontSize: 12.5),
                      ),
                      Text(d['name'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, letterSpacing: -0.3)),
                      const SizedBox(height: 2),
                      Text(
                        d['settled'] == true
                            ? L10n.t('Este bote ya se cerró', 'This pot is already closed')
                            : L10n.t(
                                'Cuota ${usd((d['quota'] as num?) ?? 0, 0)} ${d['currency'] ?? 'USDC'} · ${d['memberCount']} ${d['memberCount'] == 1 ? 'integrante' : 'integrantes'} · inicia sesión para unirte',
                                'Share ${usd((d['quota'] as num?) ?? 0, 0)} ${d['currency'] ?? 'USDC'} · ${d['memberCount']} ${d['memberCount'] == 1 ? 'member' : 'members'} · sign in to join',
                              ),
                        style: TextStyle(color: d['settled'] == true ? statusWarn : textSecondary, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------- Cuenta con correo y contraseña ----------

/// Registro e inicio de sesión con correo y contraseña (no depende de servicios externos).
/// Si el servidor tiene envío de correos, ofrece también entrar con un código.
class PasswordAuth extends StatefulWidget {
  final bool startOnRegister;
  const PasswordAuth({super.key, this.startOnRegister = false});
  @override
  State<PasswordAuth> createState() => _PasswordAuthState();
}

class _PasswordAuthState extends State<PasswordAuth> {
  late bool _register = widget.startOnRegister;
  final _name = TextEditingController(), _mail = TextEditingController(), _pass = TextEditingController();
  bool _busy = false, _show = false;
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _mail.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = Store.of(context);
    final mail = _mail.text.trim(), pass = _pass.text, nm = _name.text.trim();
    String? err;
    if (_register && nm.isEmpty) err = L10n.t('Escribe tu nombre', 'Enter your name');
    if (err == null && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) err = L10n.t('Ingresa un correo válido', 'Enter a valid email');
    if (err == null && pass.length < 8) err = L10n.t('La contraseña debe tener al menos 8 caracteres', 'Password must be at least 8 characters');
    if (err != null) return setState(() => _err = err);
    setState(() {
      _busy = true;
      _err = null;
    });
    if (s.backendStatus != BackendStatus.online) {
      await s.checkBackend();
      if (!mounted) return;
      if (s.backendStatus != BackendStatus.online) {
        return setState(() {
          _busy = false;
          _err = _wakingMessage;
        });
      }
    }
    final res = _register ? await s.registerWithPassword(mail, pass, nm) : await s.loginWithPassword(mail, pass);
    if (!mounted) return;
    if (res != null) {
      setState(() {
        _busy = false;
        _err = res;
      });
      return;
    }
    TextInput.finishAutofillContext(); // ofrece guardar la contraseña en el llavero / gestor
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('Tu cuenta', 'Your account'))),
      body: AmbientGlow(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: surface1, borderRadius: BorderRadius.circular(22), border: Border.all(color: borderSubtle)),
                  child: AutofillGroup(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _register ? L10n.t('Crea tu cuenta', 'Create your account') : L10n.t('Bienvenido de vuelta', 'Welcome back'),
                          style: const TextStyle(fontFamily: fontDisplay, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _register
                              ? L10n.t('Te creamos una wallet en Solana Devnet al instante. Sin frases semilla.', 'We create a Solana Devnet wallet for you instantly. No seed phrases.')
                              : L10n.t('Entra con tu correo y contraseña.', 'Sign in with your email and password.'),
                          style: const TextStyle(color: textSecondary, fontSize: 14, height: 1.4),
                        ),
                        const SizedBox(height: 20),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(value: false, label: Text(L10n.t('Iniciar sesión', 'Sign in'))),
                            ButtonSegment(value: true, label: Text(L10n.t('Crear cuenta', 'Sign up'))),
                          ],
                          selected: {_register},
                          onSelectionChanged: _busy ? null : (v) => setState(() {
                            _register = v.first;
                            _err = null;
                          }),
                        ),
                        const SizedBox(height: 18),
                        if (_register) ...[
                          TextField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            decoration: InputDecoration(labelText: L10n.t('Nombre', 'Name'), prefixIcon: const Icon(Icons.person_outline_rounded)),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: _mail,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          decoration: InputDecoration(labelText: L10n.t('Correo', 'Email'), prefixIcon: const Icon(Icons.mail_outline_rounded)),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pass,
                          obscureText: !_show,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                          onSubmitted: (_) => _busy ? null : _submit(),
                          decoration: InputDecoration(
                            labelText: L10n.t('Contraseña', 'Password'),
                            helperText: _register ? L10n.t('Mínimo 8 caracteres', 'Minimum 8 characters') : null,
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _show ? L10n.t('Ocultar contraseña', 'Hide password') : L10n.t('Mostrar contraseña', 'Show password'),
                              onPressed: () => setState(() => _show = !_show),
                              icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20),
                            ),
                          ),
                        ),
                        if (_err != null) ...[
                          const SizedBox(height: 12),
                          Text(_err!, style: const TextStyle(color: statusDanger, fontSize: 13, height: 1.35)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                              : Text(_register ? L10n.t('Crear cuenta', 'Sign up') : L10n.t('Iniciar sesión', 'Sign in')),
                        ),
                        if (s.emailLoginEnabled) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmailLogin())),
                            child: Text(_register
                                ? L10n.t('Prefiero entrar con un código por correo', 'I prefer to sign in with an email code')
                                : L10n.t('¿Olvidaste tu contraseña? Entra con un código', 'Forgot your password? Sign in with a code')),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
