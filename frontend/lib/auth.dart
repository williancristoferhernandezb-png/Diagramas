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

  static const _slides = [
    (
      title: 'Decidan sin chats eternos',
      desc: 'Votaciones rápidas tipo Pollar para elegir destino, fecha y lugar sin perderse en hilos infinitos.',
      tag: 'Consenso en 1 toque',
    ),
    (
      title: 'El bote rinde en automático',
      desc: 'Sus aportes en dólares digitales (USDC) generan ~6.5%–7.8% anual en Lulo o Kamino mientras llega la fecha.',
      tag: 'Rendimiento invisible',
    ),
    (
      title: 'Cero plantones de último minuto',
      desc: 'Cada participante bloquea una garantía. Quien cancela sin asistir deja parte de su aporte para quienes sí van.',
      tag: 'Escudo anti-cancelación',
    ),
  ];

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    final target = index.clamp(0, _slides.length - 1);
    _pc.animateToPage(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 920;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.7),
            radius: 1.2,
            colors: [accentPrimary.withValues(alpha: 0.12), bgCanvas],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1040 : 480),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 20, vertical: 20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight - 40),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(flex: 11, child: _showcasePane(compact: false)),
                              const SizedBox(width: 40),
                              Expanded(flex: 9, child: _authCard(s)),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _topBar(s),
                              const SizedBox(height: 16),
                              _showcasePane(compact: true),
                              const SizedBox(height: 20),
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

  Widget _topBar(AppStore s) => Row(
    children: [
      const Expanded(
        child: GradText('SplitYield', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
      ),
      const SizedBox(width: 8),
      FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          backgroundColor: surface2,
          foregroundColor: yieldMint,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          side: const BorderSide(color: borderStrong),
        ),
        onPressed: s.enterDemo,
        icon: const Icon(Icons.play_arrow_rounded, size: 17),
        label: const Text('Probar demo', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ),
    ],
  );

  Widget _showcasePane({required bool compact}) {
    final s = Store.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (!compact) ...[
          Row(
            children: [
              const GradText('SplitYield', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              const SizedBox(width: 10),
              const Pill('Solana · USDC', yieldMint),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Planes en grupo sin ghosting ni dinero parado.',
            style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.12, letterSpacing: -0.8),
          ),
          const SizedBox(height: 10),
          const Text(
            'Voten juntos, aseguren asistencia con una garantía compartida y dejen que el bote genere rendimiento automático hasta el día del evento.',
            style: TextStyle(color: textSecondary, fontSize: 15, height: 1.45),
          ),
          const SizedBox(height: 22),
        ],
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: surface1,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderSubtle),
          ),
          child: Column(
            children: [
              SizedBox(
                height: compact ? 270 : 260,
                child: PageView.builder(
                  controller: _pc,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => _slideBody(i),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Anterior',
                    onPressed: _page > 0 ? () => _goTo(_page - 1) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => _goTo(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              height: 7,
                              width: i == _page ? 24 : 7,
                              decoration: BoxDecoration(
                                color: i == _page ? yieldMint : borderStrong,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Siguiente',
                    onPressed: _page < _slides.length - 1 ? () => _goTo(_page + 1) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: s.enterDemo,
              icon: const Icon(Icons.bolt_rounded, color: yieldMint),
              label: const Text('Entrar al demo con datos precargados', style: TextStyle(color: accentPrimary)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _slideBody(int i) {
    final sl = _slides[i];
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            _SlideGraphic(index: i),
            const SizedBox(height: 12),
            Pill(sl.tag, i == 1 ? yieldMint : (i == 2 ? statusWarn : accentPrimary)),
            const SizedBox(height: 8),
            Text(
              sl.title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              sl.desc,
              style: const TextStyle(color: textSecondary, fontSize: 13, height: 1.38),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _authCard(AppStore s) => Container(
    padding: const EdgeInsets.all(26),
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
            const Expanded(
              child: Text('Empieza en segundos', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: s.enterDemo,
              child: const Text('Demo', style: TextStyle(color: accentPrimary)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text('Crea o abre tu cuenta grupal sin configurar wallets.', style: TextStyle(color: textSecondary, fontSize: 13)),
        const SizedBox(height: 20),
        _authButtons(s),
      ],
    ),
  );

  Widget _authButtons(AppStore s) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      // ── Botón Phantom (wallet real) ──
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF512DA8),
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 50),
          ),
          icon: const Text('👻', style: TextStyle(fontSize: 20)),
          label: const Text('Conectar Phantom'),
          onPressed: () => _connectPhantom(s),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          icon: const Icon(Icons.fingerprint_rounded, size: 20),
          label: const Text('Entrar con Face ID o huella'),
          onPressed: () async {
            if (await biometric(context, 'Activa tu acceso biométrico en SplitYield')) s.login('Face ID / Huella');
          },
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
          Expanded(child: _socialBtn('Google', const GoogleGMark(size: 18), () => s.login('Google'))),
          const SizedBox(width: 10),
          Expanded(child: _socialBtn('Apple', const Icon(Icons.apple, size: 20, color: textPrimary), () => s.login('Apple'))),
        ],
      ),
      const SizedBox(height: 14),
      const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.verified_user_outlined, size: 13, color: textMuted),
          SizedBox(width: 6),
          Flexible(
            child: Text(
              'Sin frases semilla · Gas \$0 · Tu cuenta se crea al instante',
              style: TextStyle(color: textMuted, fontSize: 11.5),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ],
  );

  Future<void> _connectPhantom(AppStore s) async {
    final detection = SolanaWeb.detect();
    if (detection['found'] != true) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Text('👻 ', style: TextStyle(fontSize: 24)),
              Expanded(child: Text('Phantom no detectado')),
            ],
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Necesitas la extensión Phantom para conectar tu wallet.'),
              SizedBox(height: 12),
              Text('1. Instala Phantom desde phantom.app', style: TextStyle(fontSize: 13)),
              Text('2. Crea o importa una wallet', style: TextStyle(fontSize: 13)),
              Text('3. Cambia a Devnet en Settings', style: TextStyle(fontSize: 13)),
              Text('4. Recarga esta página', style: TextStyle(fontSize: 13)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido'),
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
      snack(context, '✅ Wallet conectada: ${pubkey.substring(0, 6)}…${pubkey.substring(pubkey.length - 4)}');
    } else {
      final error = result['error'] ?? 'Error desconocido';
      snack(context, '❌ $error');
    }
  }

  Widget _socialBtn(String label, Widget icon, VoidCallback onTap) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      backgroundColor: surface2,
      side: const BorderSide(color: borderSubtle),
      minimumSize: const Size(48, 46),
    ),
    onPressed: onTap,
    icon: icon,
    label: Text(label),
  );
}

class _SlideGraphic extends StatelessWidget {
  final int index;
  const _SlideGraphic({required this.index});

  @override
  Widget build(BuildContext context) {
    if (index == 0) {
      // Pollar vector preview
      return Container(
        width: 240,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderStrong),
        ),
        child: Column(
          children: [_bar('Tulum · Airbnb cenote', 0.75, true), const SizedBox(height: 6), _bar('Medellín · Poblado', 0.25, false)],
        ),
      );
    }
    if (index == 1) {
      // Yield preview
      return Container(
        width: 240,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(gradient: heroCardGradient, borderRadius: BorderRadius.circular(14)),
        child: const Row(
          children: [
            Icon(Icons.trending_up_rounded, color: yieldMint, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '\$401.84 USDC',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  Text(
                    '+6.5% anual · Lulo / Kamino',
                    style: TextStyle(color: yieldMint, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    // Anti-cancellation shield preview
    return Container(
      width: 240,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(14)),
      child: const Row(
        children: [
          Icon(Icons.shield_outlined, color: statusWarn, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Garantía protegida', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                Text('Quien cancela deja 50% al grupo', style: TextStyle(color: textSecondary, fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(String label, double frac, bool selected) => Stack(
    children: [
      Container(
        height: 28,
        decoration: BoxDecoration(
          color: surface1,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? yieldMint.withValues(alpha: 0.5) : borderSubtle),
        ),
      ),
      FractionallySizedBox(
        widthFactor: frac,
        child: Container(
          height: 28,
          decoration: BoxDecoration(
            color: (selected ? yieldMint : accentPrimary).withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      Positioned.fill(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              if (selected) const Icon(Icons.check_circle_rounded, size: 14, color: yieldMint),
              if (selected) const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${(frac * 100).round()}%',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ],
          ),
        ),
      ),
    ],
  );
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
      body: SafeArea(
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
                        if (_err != null) ...[
                          const SizedBox(height: 8),
                          Text(_err!, style: const TextStyle(color: statusDanger, fontSize: 12.5)),
                        ],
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
      final s = Store.of(context);
      if (s.email.contains('@') && !s.email.startsWith('alex@')) {
        final guess = s.email.split('@').first;
        if (guess.isNotEmpty) _name.text = '${guess[0].toUpperCase()}${guess.substring(1)}';
      }
    });
    _run();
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
      body: SafeArea(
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
                          child: const Text('Cambiar método', style: TextStyle(color: textMuted, fontSize: 12)),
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
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: accentPrimary),
                                  )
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
    );
  }
}
