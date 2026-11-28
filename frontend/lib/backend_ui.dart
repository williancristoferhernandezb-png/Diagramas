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
    return Scaffold(
      backgroundColor: bgCanvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: accentPrimary),
            ),
            SizedBox(height: 18),
            Text('SplitYield', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
            SizedBox(height: 6),
            Text('Conectando con el servidor…', style: TextStyle(color: textSecondary, fontSize: 13)),
          ],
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
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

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
      children: [
        SkeletonBox(width: 120, height: 24),
        SizedBox(height: 8),
        SkeletonBox(width: 180, height: 12, radius: 6),
      ],
    );
  }
}

/// Banner que avisa cuando el backend no responde, con reintento.
/// No aparece mientras el backend está online o en el arranque.
class BackendBanner extends StatelessWidget {
  const BackendBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final offline = s.backendStatus == BackendStatus.offline;
    final checking = s.backendStatus == BackendStatus.checking && s.bootDone;
    if (!offline && !checking) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: statusWarn.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusWarn.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: statusWarn),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              checking ? 'Reconectando con el servidor…' : 'Sin conexión. Mostramos datos locales.',
              style: const TextStyle(fontSize: 13, color: textPrimary),
            ),
          ),
          if (offline)
            TextButton(
              onPressed: () => s.checkBackend(),
              style: TextButton.styleFrom(foregroundColor: statusWarn, padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: const Text('Reintentar', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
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
          child: GestureDetector(
            onTap: () => Store.of(context).syncGroupToBackend(g),
            child: const Pill('Sin sincronizar · reintentar', statusWarn),
          ),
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
    return _Row(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Saldo on-chain', style: const TextStyle(color: textSecondary, fontSize: 12)),
                const SizedBox(height: 2),
                Text(usd(onchain), style: tabularStyle.copyWith(fontSize: 20, fontWeight: FontWeight.w800)),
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface1,
        borderRadius: BorderRadius.circular(14),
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
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: textSecondary))),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 8)),
          child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
