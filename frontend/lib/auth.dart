import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  static const _slides = [
    (
      title: 'Decidan sin chats eternos',
      desc: 'Votaciones de un toque para elegir destino, fecha y lugar sin perderse en hilos infinitos.',
      tag: 'Consenso en 1 toque',
    ),
    (
      title: 'El bote rinde solo',
      desc: 'Los aportes en USDC generan ~6.5–7.8% anual en Lulo o Kamino mientras llega la fecha.',
      tag: 'Rendimiento on-chain',
    ),
    (
      title: 'Cero plantones',
      desc: 'Cada quien bloquea una garantía. Quien cancela deja parte de su aporte para quienes sí van.',
      tag: 'Escudo anti-cancelación',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _restartAuto();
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
      const Flexible(child: BrandLockup(size: 28)),
      const SizedBox(width: 12),
      const Spacer(),
      if (wide) ...[const NetworkPill(label: 'Solana Devnet'), const SizedBox(width: 10)],
      _GlassChipButton(icon: Icons.play_arrow_rounded, label: 'Probar demo', onTap: s.enterDemo),
    ],
  );

  Widget _showcasePane({required bool compact}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (!compact) ...[
          const Text(
            'Planes en grupo\nque rinden en Solana.',
            style: TextStyle(fontFamily: fontDisplay, fontSize: 52, fontWeight: FontWeight.w700, height: 1.04, letterSpacing: -2.0),
          ),
          const SizedBox(height: 16),
          const SizedBox(
            width: 520,
            child: Text(
              'Voten juntos, aseguren la asistencia con una garantía compartida y dejen que el bote genere rendimiento hasta el día del plan.',
              style: TextStyle(color: textSecondary, fontSize: 16.5, height: 1.5, letterSpacing: -0.2),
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
        const Text(
          'Empieza en segundos',
          style: TextStyle(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
        ),
        const SizedBox(height: 6),
        const Text('Conecta tu wallet o crea una cuenta sin frases semilla.', style: TextStyle(color: textSecondary, fontSize: 14, height: 1.4)),
        const SizedBox(height: 24),
        _authButtons(s),
      ],
    ),
  );

  Widget _authButtons(AppStore s) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      // CTA principal: wallet Solana (Phantom, Solflare, Backpack).
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          icon: const Icon(Icons.account_balance_wallet_rounded, size: 19),
          label: const Text('Conectar wallet'),
          onPressed: () => _connectWallet(s),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.mail_outline_rounded, size: 19),
          label: const Text('Continuar con correo'),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmailLogin())),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(child: _socialBtn('Google', const GoogleGMark(size: 17), () => s.login('Google'))),
          const SizedBox(width: 10),
          Expanded(child: _socialBtn('Apple', const Icon(Icons.apple, size: 20, color: textPrimary), () => s.login('Apple'))),
          const SizedBox(width: 10),
          Expanded(
            child: _socialBtn('Passkey', const Icon(Icons.fingerprint_rounded, size: 19, color: textPrimary), () async {
              if (await biometric(context, 'Activa tu passkey en SplitYield')) s.login('Passkey');
            }),
          ),
        ],
      ),
      const SizedBox(height: 18),
      const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SolanaMark(size: 11, mono: true),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'Sin frases semilla  ·  Gas \$0  ·  Sobre Solana',
              style: TextStyle(color: textMuted, fontSize: 12, letterSpacing: -0.05),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ],
  );

  Future<void> _connectWallet(AppStore s) async {
    final detection = SolanaWeb.detect();
    if (detection['found'] != true) {
      if (!mounted) return;
      showAdaptiveModal(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ModalHeader(title: 'No encontramos una wallet', subtitle: 'Necesitas una extensión de Solana en este navegador.'),
            const SizedBox(height: 18),
            for (final (i, step) in const [
              'Instala Phantom, Solflare o Backpack',
              'Crea o importa una wallet',
              'Cambia la red a Devnet en ajustes',
              'Recarga esta página',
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
              child: FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido')),
            ),
          ],
        ),
      );
      return;
    }

    final result = await SolanaWeb.connect();
    if (!mounted) return;

    if (result['connected'] == true && result['publicKey'] != null) {
      final pubkey = result['publicKey'] as String;
      final providerName = detection['name'] as String? ?? 'Wallet';
      s.loginWithWallet(pubkey, providerName);
      SolanaWeb.getBalance(pubkey).then((bal) {
        if (bal['sol'] != null) {
          s.updateBalances(sol: (bal['sol'] as num).toDouble());
        }
      });
      snack(context, '$providerName conectada · ${pubkey.substring(0, 4)}…${pubkey.substring(pubkey.length - 4)}');
    } else {
      snack(context, 'No se pudo conectar: ${result['error'] ?? 'error desconocido'}');
    }
  }

  Widget _socialBtn(String label, Widget icon, VoidCallback onTap) => OutlinedButton(
    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), padding: const EdgeInsets.symmetric(horizontal: 8)),
    onPressed: onTap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 7),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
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

  Future<void> _next() async {
    if (!_sent) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_mail.text.trim())) {
        return setState(() => _err = 'Ingresa un correo válido');
      }
      setState(() => _busy = true);
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _sent = true;
        _err = null;
      });
      _startCooldown();
      return;
    }
    if (_otp.text.length != 6) return setState(() => _err = 'Ingresa los 6 dígitos del código');
    Navigator.pop(context);
    Store.of(context).login('Correo', mail: _mail.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Acceso por correo')),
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
                              onPressed: () => setState(() {
                                _sent = false;
                                _otp.clear();
                                _err = null;
                              }),
                            ),
                          ),
                        Text(
                          _sent ? 'Revisa tu correo' : '¿Cuál es tu correo?',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _sent
                              ? 'Te enviamos un código de 6 dígitos. (Demo: ingresa cualquier número)'
                              : 'Te enviaremos un código único. Sin contraseñas que recordar.',
                          style: const TextStyle(color: textSecondary, fontSize: 13.5),
                        ),
                        const SizedBox(height: 20),
                        if (!_sent)
                          TextField(
                            controller: _mail,
                            autofocus: true,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              hintText: 'nombre@correo.com',
                              errorText: _err,
                              prefixIcon: const Icon(Icons.mail_outline_rounded),
                            ),
                            onChanged: (_) {
                              if (_err != null) setState(() => _err = null);
                            },
                            onSubmitted: (_) => _next(),
                          )
                        else ...[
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
                              TextButton(
                                onPressed: () {
                                  _otp.text = '482910';
                                  _next();
                                },
                                child: const Text('Usar código demo', style: TextStyle(color: accentPrimary)),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: _resendSec == 0 ? _startCooldown : null,
                                child: Text(_resendSec == 0 ? 'Reenviar' : 'Reenviar (${_resendSec}s)'),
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
                                : Text(_sent ? 'Verificar código' : 'Enviar código'),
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
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: widget.controller,
            builder: (_, _) {
              final text = widget.controller.text;
              return Row(
                children: [
                  for (var i = 0; i < 6; i++)
                    Expanded(
                      child: Container(
                        height: 52,
                        margin: EdgeInsets.only(right: i == 5 ? 0 : 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: surface2,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: i == text.length ? accentPrimary : (i < text.length ? yieldMint.withValues(alpha: 0.6) : borderSubtle),
                            width: i == text.length ? 1.6 : 1,
                          ),
                        ),
                        child: Text(
                          i < text.length ? text[i] : '•',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: i < text.length ? textPrimary : textMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0.001,
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                autofocus: true,
                expands: true,
                maxLines: null,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                onChanged: widget.onChanged,
              ),
            ),
          ),
        ],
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
            'Conectando con ${s.walletProvider ?? s.authMethod}',
            'Verificando balance en Solana Devnet',
            'Activando firmas y bóveda on-chain',
            'Sincronizando sesión (${s.solBalance.toStringAsFixed(4)} SOL)',
          ]
        : [
            'Creando tu cuenta segura',
            'Protegiendo acceso con ${s.authMethod}',
            'Activando transferencias con Gas \$0',
            'Conectando dólares digitales (USDC)',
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
                              done ? 'Tu cuenta está lista' : 'Preparando tu cuenta…',
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                            ),
                          ),
                          if (!done)
                            TextButton(
                              onPressed: () => setState(() => _step = steps.length),
                              child: const Text('Saltar', style: TextStyle(color: accentPrimary)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text('Acceso activado con ${s.authMethod}', style: const TextStyle(color: textSecondary, fontSize: 13)),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(minimumSize: const Size(0, 30), padding: const EdgeInsets.symmetric(horizontal: 8)),
                            onPressed: s.logout,
                            child: const Text('Cambiar método', style: TextStyle(fontSize: 13)),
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
                                                '${s.wallet.substring(0, 6)}…${s.wallet.substring(s.wallet.length - 6)}',
                                                style: monoStyle.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                                              ),
                                              const Text(
                                                'Solo tú controlas tus fondos · Red Solana',
                                                style: TextStyle(color: textSecondary, fontSize: 11.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Copiar dirección',
                                          icon: const Icon(Icons.copy_rounded, size: 18, color: textSecondary),
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: s.wallet));
                                            snack(context, 'Dirección copiada al portapapeles');
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  const SizedBox(height: 18),
                                  const Text('¿Cómo te llamas?', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _name,
                                    textInputAction: TextInputAction.done,
                                    decoration: const InputDecoration(
                                      hintText: 'Tu nombre o apodo (ej. Alex)',
                                      prefixIcon: Icon(Icons.person_outline_rounded),
                                    ),
                                    onSubmitted: (_) => s.finishProfile(_name.text),
                                  ),
                                  const SizedBox(height: 18),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(onPressed: () => s.finishProfile(_name.text), child: const Text('Empezar')),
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
