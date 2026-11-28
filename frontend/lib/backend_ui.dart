// Widgets de estado de conexión con el backend: arranque, skeletons,
// banner sin conexión, chip de sincronización y saldo on-chain con fallback.

import 'package:flutter/material.dart';

import 'store.dart';
import 'theme.dart';

/// Pantalla de arranque mientras se consulta /api/status.
class BootScreen extends StatelessWidget {
  const BootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: bgCanvas,
      body: AmbientGlow(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandMark(size: 64),
              SizedBox(height: 22),
              Text(
                'SplitYield',
                style: TextStyle(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
              ),
              SizedBox(height: 28),
              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: textSecondary)),
              SizedBox(height: 12),
              Text('Conectando…', style: TextStyle(color: textMuted, fontSize: 13)),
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
                      checking ? 'Reconectando con el servidor…' : 'Modo sin conexión · datos locales',
                      style: const TextStyle(fontSize: 13, color: textSecondary, letterSpacing: -0.1),
                    ),
                  ),
                  SizedBox(
                    height: 36,
                    child: TextButton(
                      onPressed: offline ? () => s.checkBackend() : null,
                      child: const Text('Reintentar', style: TextStyle(fontSize: 13.5)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Estado de sincronización de un bote con el backend (para tarjetas de grupo).
class SyncChip extends StatelessWidget {
  final Group g;
  const SyncChip(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    switch (g.syncState) {
      case SyncState.synced:
      case SyncState.none:
        return const SizedBox.shrink();
      case SyncState.pending:
        return const SkeletonBox(width: 64, height: 20, radius: 10);
      case SyncState.failed:
        return Tooltip(
          message: g.syncError ?? 'No se pudo sincronizar',
          child: GestureDetector(onTap: () => Store.of(context).syncGroupToBackend(g), child: const Pill('Sin sincronizar · reintentar', statusWarn)),
        );
    }
  }
}

/// Saldo real del bote leído del backend, con skeleton, error y fallback al saldo local.
class OnchainVaultCard extends StatelessWidget {
  final Group g;
  const OnchainVaultCard(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final localLabel = 'Saldo local: ${usd(g.vault)}';

    // Bote local que nunca intentó sincronizar (p. ej. los de la demo): nada que mostrar.
    if (g.boteId == null && g.syncState == SyncState.none) return const SizedBox.shrink();

    // Aún no existe en el servidor.
    if (g.boteId == null) {
      if (g.syncState == SyncState.pending) {
        return const _Row(child: VaultSkeleton());
      }
      return _Row(
        child: _Message(
          icon: Icons.cloud_off_rounded,
          color: statusWarn,
          text: '${g.syncError ?? 'Este bote aún no está en el servidor.'} · $localLabel',
          action: 'Reintentar',
          onAction: () => s.syncGroupToBackend(g),
        ),
      );
    }

    if (g.vaultLoading && g.onchainVault == null) {
      return const _Row(child: VaultSkeleton());
    }

    if (g.vaultError != null) {
      return _Row(
        child: _Message(
          icon: Icons.error_outline_rounded,
          color: statusDanger,
          text: '${g.vaultError} · $localLabel',
          action: 'Reintentar',
          onAction: () => s.refreshGroupVault(g),
        ),
      );
    }

    final onchain = g.onchainVault ?? 0;
    final currLabel = g.currency == 'SOL' ? 'SOL' : 'USDC';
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
                    Text('Saldo on-chain · $currLabel', style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  g.currency == 'SOL' ? '${onchain.toStringAsFixed(4)} SOL' : usd(onchain),
                  style: tabularStyle.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Actualizar saldo',
            onPressed: g.vaultLoading ? null : () => s.refreshGroupVault(g),
            icon: Icon(Icons.refresh_rounded, color: textSecondary, size: 20),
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
