// Widgets de estado de conexión con el backend: arranque, skeletons,
// banner sin conexión, chip de sincronización y saldo on-chain con fallback.

import 'package:flutter/material.dart';

import 'l10n.dart';
import 'solana_web.dart';
import 'store.dart';
import 'theme.dart';

/// Pantalla de arranque mientras se consulta /api/status.
class BootScreen extends StatelessWidget {
  const BootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgCanvas,
      body: AmbientGlow(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 64),
              const SizedBox(height: 22),
              const Text(
                'Pernil',
                style: TextStyle(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
              ),
              const SizedBox(height: 28),
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: textSecondary)),
              const SizedBox(height: 12),
              Text(L10n.t('Conectando…', 'Connecting…'), style: const TextStyle(color: textMuted, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bloque gris que pulsa mientras llega la información.
class SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  const SkeletonBox({super.key, required this.width, required this.height, this.radius = 8});

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Opacity(
        opacity: 0.45 + 0.35 * _c.value,
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(widget.radius)),
        ),
      ),
    );
  }
}

/// Skeleton con la forma del saldo de una tarjeta de bote.
class VaultSkeleton extends StatelessWidget {
  const VaultSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [SkeletonBox(width: 120, height: 24), SizedBox(height: 8), SkeletonBox(width: 180, height: 12, radius: 6)],
    );
  }
}

/// Aviso discreto cuando el backend no responde, con reintento.
/// No aparece mientras el backend está online o en el arranque.
class BackendBanner extends StatelessWidget {
  const BackendBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final offline = s.backendStatus == BackendStatus.offline;
    final checking = s.backendStatus == BackendStatus.checking && s.bootDone;

    return AnimatedSize(
      duration: motionBase,
      curve: motionCurve,
      alignment: Alignment.topCenter,
      child: !offline && !checking
          ? const SizedBox(width: double.infinity)
          : Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderSubtle),
              ),
              child: Row(
                children: [
                  if (checking)
                    const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: textSecondary))
                  else
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: statusWarn,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: statusWarn.withValues(alpha: 0.5), blurRadius: 6)],
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      checking
                          ? (s.live
                              ? L10n.t('Despertando el servidor…', 'Waking up server…')
                              : L10n.t('Reconectando con el servidor…', 'Reconnecting to server…'))
                          : (s.live
                              ? L10n.t('Sin conexión · mostrando tu última copia', 'Offline · showing cached data')
                              : L10n.t('Modo sin conexión · datos locales', 'Offline mode · local data')),
                      style: const TextStyle(fontSize: 13, color: textSecondary, letterSpacing: -0.1),
                    ),
                  ),
                  SizedBox(
                    height: 36,
                    child: TextButton(
                      onPressed: offline ? () => s.checkBackend() : null,
                      child: Text(L10n.t('Reintentar', 'Retry'), style: const TextStyle(fontSize: 13.5)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Saldo real de la bóveda del bote en la cadena (solo botes conectados), con skeleton y reintento.
class OnchainVaultCard extends StatelessWidget {
  final Group g;
  const OnchainVaultCard(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    if (!g.live) return const SizedBox.shrink(); // la demo no tiene bóveda real

    if (g.vaultLoading && g.onchainVault == null) return const _Row(child: VaultSkeleton());

    if (g.vaultError != null && g.onchainVault == null) {
      return _Row(
        child: _Message(
          icon: Icons.cloud_off_rounded,
          color: statusWarn,
          text: L10n.t(
            'No pudimos leer el saldo en la red. Contabilidad del bote: ${usd(g.vault)}',
            'Could not read on-chain balance. Pot ledger: ${usd(g.vault)}',
          ),
          action: L10n.t('Reintentar', 'Retry'),
          onAction: () => s.refreshGroupVault(g),
        ),
      );
    }

    final onchain = g.onchainVault ?? 0;
    final isSol = g.currency == 'SOL';
    return _Row(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SolanaMark(size: 11),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text('Bóveda on-chain · ${isSol ? 'SOL' : 'USDC'}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isSol ? '${onchain.toStringAsFixed(4)} SOL' : usd(onchain),
                  style: tabularStyle.copyWith(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4),
                ),
              ],
            ),
          ),
          if (g.bovedaPublicKey != null)
            IconButton(
              tooltip: 'Ver en Solana Explorer',
              onPressed: () => SolanaWeb.openUrl('https://explorer.solana.com/address/${g.bovedaPublicKey}?cluster=devnet'),
              icon: const Icon(Icons.open_in_new_rounded, color: textSecondary, size: 19),
            ),
          IconButton(
            tooltip: 'Actualizar saldo',
            onPressed: g.vaultLoading ? null : () => s.refreshGroupVault(g),
            icon: g.vaultLoading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 1.8, color: textSecondary))
                : const Icon(Icons.refresh_rounded, color: textSecondary, size: 20),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final Widget child;
  const _Row({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderSubtle),
      ),
      child: child,
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  final String action;
  final VoidCallback onAction;
  const _Message({required this.icon, required this.color, required this.text, required this.action, required this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, color: textSecondary)),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 8)),
          child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
