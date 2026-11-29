import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend_ui.dart';
import 'solana_web.dart';
import 'group.dart';
import 'store.dart';
import 'theme.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _deepLinkHandled = false;

  void _openCreate() => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateGroupScreen()));

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);

    // Manejar deep link /b/CODE una sola vez al cargar
    if (!_deepLinkHandled && s.pendingInviteCode != null) {
      _deepLinkHandled = true;
      final code = s.pendingInviteCode!;
      s.pendingInviteCode = null;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (s.live) {
          try {
            final g = await s.joinLive(code);
            if (!mounted) return;
            Navigator.push(this.context, MaterialPageRoute(builder: (_) => GroupScreen(g)));
          } catch (e) {
            if (!mounted) return;
            snack(this.context, e.toString());
          }
          return;
        }
        final g = s.joinByCode(code);
        if (g != null && mounted) {
          Navigator.push(this.context, MaterialPageRoute(builder: (_) => GroupScreen(g)));
        }
      });
    }

    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 840;
    final wideRail = width >= 1200;
    final actionBadge = s.totalActionItems;

    final body = AmbientGlow(
      intensity: 0.7,
      child: IndexedStack(
        index: _tab,
        children: [
          GroupsTab(onCreateGroup: _openCreate, onOpenActivity: () => setState(() => _tab = 1)),
          const ActivityTab(),
          const ProfileTab(),
        ],
      ),
    );

    if (desktop) {
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: wideRail ? 236 : 84,
              decoration: const BoxDecoration(
                color: bgShell,
                border: Border(right: BorderSide(color: borderSubtle)),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: wideRail ? 18 : 12, vertical: 18),
                      child: Row(
                        mainAxisAlignment: wideRail ? MainAxisAlignment.start : MainAxisAlignment.center,
                        children: [if (wideRail) const Flexible(child: BrandLockup(size: 30)) else const BrandMark(size: 34)],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: wideRail ? 16 : 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: wideRail
                            ? FilledButton.icon(
                                style: FilledButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 14)),
                                onPressed: _openCreate,
                                icon: const Icon(Icons.add_rounded, size: 20),
                                label: const Text('Nuevo bote', style: TextStyle(fontSize: 14)),
                              )
                            : FilledButton(
                                style: FilledButton.styleFrom(minimumSize: const Size(44, 44), padding: EdgeInsets.zero),
                                onPressed: _openCreate,
                                child: const Icon(Icons.add_rounded, size: 20),
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _railItem(0, Icons.groups_outlined, Icons.groups_rounded, 'Botes', wideRail, badge: actionBadge),
                    _railItem(1, Icons.notifications_none_rounded, Icons.notifications_rounded, 'Actividad', wideRail),
                    _railItem(2, Icons.person_outline_rounded, Icons.person_rounded, 'Perfil', wideRail),
                    const Spacer(),
                    if (wideRail)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: surface1,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderSubtle),
                          ),
                          child: Row(
                            children: [
                              Avatar(s.name, size: 34),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                    ),
                                    Text(
                                      s.live
                                          ? '${usd(s.usdcBalance)} · ${s.solBalance.toStringAsFixed(3)} SOL'
                                          : '${usd(s.balance)} disp.',
                                      style: tabularStyle.copyWith(color: yieldMint, fontSize: 11.5),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      floatingActionButton: _tab == 0 && s.groups.isNotEmpty
          ? FloatingActionButton.extended(onPressed: _openCreate, icon: const Icon(Icons.add_rounded), label: const Text('Nuevo bote'))
          : null,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: borderSubtle)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(
              icon: Badge(isLabelVisible: actionBadge > 0, label: Text('$actionBadge'), child: const Icon(Icons.groups_outlined)),
              selectedIcon: Badge(isLabelVisible: actionBadge > 0, label: Text('$actionBadge'), child: const Icon(Icons.groups_rounded)),
              label: 'Botes',
              tooltip: '',
            ),
            const NavigationDestination(
              icon: Icon(Icons.notifications_none_rounded),
              selectedIcon: Icon(Icons.notifications_rounded),
              label: 'Actividad',
              tooltip: '',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Perfil',
              tooltip: '',
            ),
          ],
        ),
      ),
    );
  }

  Widget _railItem(int idx, IconData icon, IconData activeIcon, String label, bool wide, {int badge = 0}) {
    final selected = _tab == idx;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 10, vertical: 3),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _tab = idx),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 0, vertical: 11),
            decoration: BoxDecoration(
              color: selected ? Colors.white.withValues(alpha: 0.07) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? borderSubtle : Colors.transparent),
            ),
            child: Row(
              mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Badge(
                  isLabelVisible: badge > 0,
                  label: Text('$badge'),
                  child: Icon(selected ? activeIcon : icon, color: selected ? textPrimary : textSecondary, size: 21),
                ),
                if (wide) ...[
                  const SizedBox(width: 12),
                  Text(
                    label,
                    style: TextStyle(
                      color: selected ? textPrimary : textSecondary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- BOTES ----------------

class GroupsTab extends StatelessWidget {
  final VoidCallback onCreateGroup;
  final VoidCallback? onOpenActivity;
  const GroupsTab({super.key, required this.onCreateGroup, this.onOpenActivity});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final wideDashboard = MediaQuery.sizeOf(context).width >= 1220;

    return SafeArea(
      child: ResponsiveCenter(
        maxWidth: wideDashboard ? 1260 : 880,
        child: wideDashboard
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _mainColumn(context, s, showHeaderCreate: false)),
                  const SizedBox(width: 24),
                  SizedBox(
                    width: 350,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 18, right: 20),
                      child: _RecentActivityPanel(s: s, onSeeAll: onOpenActivity),
                    ),
                  ),
                ],
              )
            : _mainColumn(context, s, showHeaderCreate: MediaQuery.sizeOf(context).width >= 840),
      ),
    );
  }

  Widget _mainColumn(BuildContext context, AppStore s, {required bool showHeaderCreate}) {
    return Scrollbar(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
        children: [
          const BackendBanner(),
          Row(
            children: [
              Avatar(s.name, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Hola,', style: TextStyle(color: textSecondary, fontSize: 13.5, letterSpacing: -0.1)),
                    Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: fontDisplay, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                    ),
                  ],
                ),
              ),
              const NetworkPill(label: 'Devnet'),
              if (showHeaderCreate) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                  onPressed: onCreateGroup,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Nuevo bote', style: TextStyle(fontSize: 13)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),
          _portfolioHero(context, s),
          const SizedBox(height: 30),
          Row(
            children: [
              const Text('Tus botes', style: sectionTitleStyle),
              const SizedBox(width: 8),
              Text(
                '${s.groups.length}',
                style: tabularStyle.copyWith(color: textMuted, fontSize: 17, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (s.groups.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: surface1,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderSubtle),
              ),
              child: Column(
                children: [
                  const Icon(Icons.savings_outlined, size: 38, color: textMuted),
                  const SizedBox(height: 10),
                  const Text(
                    'Aún no tienes botes activos.\nCrea uno para organizar tu próximo plan y poner a rendir las cuotas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(onPressed: onCreateGroup, icon: const Icon(Icons.add_rounded), label: const Text('Crear primer bote')),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (_, constraints) {
                final twoCol = constraints.maxWidth >= 680;
                if (!twoCol) {
                  return Column(
                    children: [for (final g in s.groups) Padding(padding: const EdgeInsets.only(bottom: 12), child: GroupCard(g))],
                  );
                }
                final cardWidth = (constraints.maxWidth - 12) / 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [for (final g in s.groups) SizedBox(width: cardWidth, child: GroupCard(g))],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _portfolioHero(BuildContext context, AppStore s) {
    final live = s.live;
    final availableUsd = live ? s.usdcBalance : s.balance;
    final displayLocked = s.lockedInGroups;
    final displayYield = s.totalYield;
    final groupCount = s.activeGroupsCount;
    final totalUsd = availableUsd + displayLocked + displayYield;
    final needsGas = s.walletConnected && s.solBalance < 0.002;
    final needsUsdc = live && s.usdcBalance == 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: heroCardGradient,
        border: Border.all(color: borderSubtle),
        boxShadow: [BoxShadow(color: solPurple.withValues(alpha: 0.10), blurRadius: 40, offset: const Offset(0, 16))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(live ? 'BALANCE EN DEVNET' : 'PATRIMONIO TOTAL', style: overlineStyle)),
              if (live)
                Pill(
                  s.walletProvider ?? (s.custodial ? 'SplitYield' : 'Wallet'),
                  accentPrimary,
                  icon: Icons.account_balance_wallet_rounded,
                )
              else
                const NetworkPill(label: 'USDC'),
            ],
          ),
          const SizedBox(height: 12),
          _HeroAmount(
            value: usd(totalUsd).substring(1),
            prefix: '\$',
            unit: 'USDC',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.arrow_upward_rounded, size: 14, color: yieldMint),
              const SizedBox(width: 3),
              Text(
                '+${usd(displayYield, 4)}',
                style: tabularStyle.copyWith(color: yieldMint, fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 6),
              const Flexible(
                child: Text(
                  'rendimiento acumulado',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: textSecondary, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: borderSubtle),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _HeroStat(
                    label: live ? 'Disponible · ${s.solBalance.toStringAsFixed(3)} SOL' : 'Disponible',
                    value: usd(availableUsd),
                  ),
                ),
                Container(width: 1, color: borderSubtle, margin: const EdgeInsets.symmetric(horizontal: 14)),
                Expanded(
                  child: _HeroStat(
                    label: 'En botes · $groupCount',
                    value: usd(displayLocked),
                    valueColor: yieldMint,
                  ),
                ),
              ],
            ),
          ),
          if (needsGas || needsUsdc) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: statusWarn.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: statusWarn.withValues(alpha: 0.22)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(Icons.info_outline_rounded, color: statusWarn, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      needsGas
                          ? 'Tu wallet necesita un poco de SOL para pagar comisiones en Devnet.'
                          : 'Pide USDC de prueba en el faucet para aportar a un bote.',
                      style: const TextStyle(color: textSecondary, fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 8)),
                    onPressed: () => _openFaucetModal(context),
                    child: const Text('Pedir', style: TextStyle(color: yieldMint, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          // En pantallas anchas las acciones no se dispersan: ancho máximo y alineadas a la izquierda.
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: live
                    ? [
                        _ActionCircle(icon: Icons.water_drop_rounded, label: 'Faucet', primary: true, onTap: () => _openFaucetModal(context)),
                        _ActionCircle(icon: Icons.qr_code_rounded, label: 'Recibir', onTap: () => _receive(context)),
                        _ActionCircle(icon: Icons.qr_code_scanner_rounded, label: 'Unirme', onTap: () => _openJoinModal(context)),
                        _ActionCircle(icon: Icons.refresh_rounded, label: 'Actualizar', onTap: () => _refreshBalance(context)),
                      ]
                    : [
                        _ActionCircle(icon: Icons.add_rounded, label: 'Recargar', primary: true, onTap: () => _addFunds(context)),
                        _ActionCircle(icon: Icons.qr_code_rounded, label: 'Recibir', onTap: () => _receive(context)),
                        _ActionCircle(icon: Icons.qr_code_scanner_rounded, label: 'Unirme', onTap: () => _openJoinModal(context)),
                      ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Refresca saldos, botes y movimientos desde el servidor.
  Future<void> _refreshBalance(BuildContext context) async {
    final s = Store.of(context);
    if (!s.live) return;
    snack(context, 'Actualizando saldos y botes…');
    await s.refreshAll();
    if (context.mounted && s.backendStatus == BackendStatus.online) {
      snack(context, 'Actualizado: ${usd(s.usdcBalance)} · ${s.solBalance.toStringAsFixed(4)} SOL');
    }
  }

  void _openFaucetModal(BuildContext context) {
    final s = Store.of(context);
    String? loadingCurrency;
    String? err;
    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          Future<void> request(String currency) async {
            set(() {
              loadingCurrency = currency;
              err = null;
            });
            final e = await s.requestFaucet(currency);
            if (!c.mounted) return;
            if (e == null) {
              Navigator.pop(c);
            } else {
              set(() {
                loadingCurrency = null;
                err = e;
              });
            }
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ModalHeader(
                title: 'Faucet Devnet',
                subtitle: 'Fondos de prueba reales en Solana Devnet (sin valor comercial)',
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: loadingCurrency != null ? null : () => request('USDC'),
                  icon: loadingCurrency == 'USDC'
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                      : const Icon(Icons.toll_rounded, size: 19),
                  label: Text(loadingCurrency == 'USDC' ? 'Enviando USDC…' : 'Recibir USDC de prueba'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: loadingCurrency != null ? null : () => request('SOL'),
                  icon: loadingCurrency == 'SOL'
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: textPrimary))
                      : const Icon(Icons.water_drop_outlined, size: 19),
                  label: Text(loadingCurrency == 'SOL' ? 'Enviando SOL…' : 'Recibir SOL para comisiones'),
                ),
              ),
              if (err != null) ...[
                const SizedBox(height: 12),
                Text(err!, style: const TextStyle(color: statusDanger, fontSize: 12.5)),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '¿Necesitas más SOL? Usa el faucet oficial de Solana.',
                      style: TextStyle(color: textMuted, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: s.wallet));
                      SolanaWeb.openUrl('https://faucet.solana.com');
                      snack(context, 'Dirección copiada · pégala en faucet.solana.com');
                    },
                    child: const Text('Abrir faucet', style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  void _addFunds(BuildContext context) {
    final s = Store.of(context);
    showAdaptiveModal(
      context,
      builder: (c) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ModalHeader(title: 'Recargar dólares (USDC)', subtitle: 'Transferencia o tarjeta al instante · Comisión \$0 (demo)'),
          const SizedBox(height: 18),
          Row(
            children: [
              for (final v in [25, 50, 100, 250])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: v == 250 ? 0 : 8),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                      onPressed: () {
                        s.addFunds(v.toDouble());
                        Navigator.pop(c);
                        snack(context, 'Listo: +\$$v.00 USDC agregados a tu saldo');
                      },
                      child: Text('\$$v', style: tabularStyle.copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: surface1,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderSubtle),
            ),
            child: const Row(
              children: [
                Icon(Icons.credit_card_rounded, color: textSecondary),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tarjeta •••• 4242', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text('Comisión \$0 · Gas \$0 (simulado)', style: TextStyle(color: textSecondary, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _receive(BuildContext context) {
    final s = Store.of(context);
    showAdaptiveModal(
      context,
      builder: (c) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ModalHeader(title: 'Recibir dólares (USDC)', subtitle: 'Red Solana · Sin frases semilla · Gas \$0'),
          const SizedBox(height: 18),
          FakeQr('solana:${s.wallet}?spl-token=USDC', size: 172),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: surface1,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderSubtle),
            ),
            child: SelectableText(
              s.wallet,
              textAlign: TextAlign.center,
              style: monoStyle.copyWith(fontSize: 12, color: textSecondary),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: s.wallet));
                snack(context, 'Dirección copiada al portapapeles');
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copiar dirección'),
            ),
          ),
        ],
      ),
    );
  }

  void _openJoinModal(BuildContext context, {bool initialQrTab = false}) {
    final s = Store.of(context);
    final ctl = TextEditingController();
    var mode = initialQrTab ? 1 : 0;
    String? err;
    Group? preview;
    Map<String, dynamic>? livePreview;
    var previewLoading = false;
    var joining = false;
    var lastLookup = '';

    String extractCode(String raw) {
      final t = raw.trim().toUpperCase();
      if (t.contains('/B/')) return t.split('/B/').last.replaceAll(RegExp(r'[^A-Z0-9]'), '').padRight(6).substring(0, 6).trim();
      return t;
    }

    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          void updateCode(String v) {
            if (!s.live) {
              final p = s.previewByCode(v);
              set(() {
                err = null;
                preview = p;
              });
              return;
            }
            final code = extractCode(v);
            lastLookup = code;
            if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
              set(() {
                err = null;
                livePreview = null;
                previewLoading = false;
              });
              return;
            }
            final existing = s.groups.where((g) => g.code == code).firstOrNull;
            if (existing != null) {
              set(() {
                err = null;
                preview = existing;
                livePreview = null;
                previewLoading = false;
              });
              return;
            }
            set(() {
              err = null;
              preview = null;
              livePreview = null;
              previewLoading = true;
            });
            s.previewLive(code).then((info) {
              if (!c.mounted || lastLookup != code) return;
              set(() {
                livePreview = info;
                previewLoading = false;
              });
            }).catchError((e) {
              if (!c.mounted || lastLookup != code) return;
              set(() {
                livePreview = null;
                previewLoading = false;
                err = e.toString();
              });
            });
          }

          Future<void> joinNow() async {
            if (!s.live) {
              final g = s.joinByCode(ctl.text);
              if (g == null) return set(() => err = 'El código debe tener 6 letras o números');
              Navigator.pop(c);
              Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(g)));
              return;
            }
            final code = extractCode(ctl.text);
            if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
              return set(() => err = 'El código debe tener 6 letras o números');
            }
            set(() {
              joining = true;
              err = null;
            });
            try {
              final g = await s.joinLive(code);
              if (!c.mounted) return;
              Navigator.pop(c);
              if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(g)));
            } catch (e) {
              if (!c.mounted) return;
              set(() {
                joining = false;
                err = e.toString();
              });
            }
          }

          final prevKind = preview?.kind ?? (livePreview?['kind'] as String?);
          final prevName = preview?.name ?? (livePreview?['name'] as String?);
          final prevQuota = preview?.quota ?? ((livePreview?['quota'] as num?)?.toDouble() ?? 0);
          final prevPenalty = preview?.penalty ?? ((livePreview?['penalty'] as num?)?.toDouble() ?? 0);
          final prevProtocol = preview?.protocol ?? (livePreview?['protocol'] as String? ?? 'Lulo');
          final prevCurrency = preview?.currency ?? (livePreview?['currency'] as String? ?? 'USDC');

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ModalHeader(title: 'Unirme a un bote', subtitle: 'Ingresa el código de 6 caracteres o pega el enlace'),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, icon: Icon(Icons.pin_outlined, size: 17), label: Text('Código / Enlace')),
                    ButtonSegment(value: 1, icon: Icon(Icons.qr_code_scanner_rounded, size: 17), label: Text('Escanear QR')),
                  ],
                  selected: {mode},
                  onSelectionChanged: (v) => set(() => mode = v.first),
                ),
              ),
              const SizedBox(height: 16),
              if (mode == 0) ...[
                TextField(
                  controller: ctl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Código de 6 caracteres',
                    hintText: 'Ej. SOFI26',
                    errorText: err,
                    suffixIcon: !s.live
                        ? TextButton(
                            onPressed: () {
                              ctl.text = 'SOFI26';
                              updateCode('SOFI26');
                            },
                            child: const Text('Probar SOFI26', style: TextStyle(color: yieldMint, fontSize: 12)),
                          )
                        : IconButton(
                            tooltip: 'Pegar',
                            icon: const Icon(Icons.content_paste_rounded, size: 18),
                            onPressed: () async {
                              final data = await Clipboard.getData('text/plain');
                              final text = data?.text?.trim() ?? '';
                              if (text.isNotEmpty) {
                                ctl.text = text;
                                updateCode(text);
                              }
                            },
                          ),
                  ),
                  onChanged: updateCode,
                ),
                if (previewLoading) ...[
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 10),
                      Text('Buscando bote…', style: TextStyle(color: textSecondary, fontSize: 13)),
                    ],
                  ),
                ],
                if (prevName != null && prevKind != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: surface1,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderSubtle),
                    ),
                    child: Row(
                      children: [
                        GroupGlyph(prevKind, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(prevName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              Text(
                                'Aporte ${usd(prevQuota, 0)} $prevCurrency · ${(prevPenalty * 100).round()}% retención · $prevProtocol',
                                style: const TextStyle(color: textSecondary, fontSize: 12),
                              ),
                              if (livePreview != null && (livePreview!['creatorName'] as String?)?.isNotEmpty == true)
                                Text(
                                  'Organiza ${livePreview!['creatorName']} · ${livePreview!['memberCount']} integrantes',
                                  style: const TextStyle(color: textMuted, fontSize: 11.5),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: joining ? null : joinNow,
                    child: joining
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                        : Text(
                            prevName == null
                                ? 'Unirme al bote'
                                : (preview != null && !preview!.id.startsWith('preview_'))
                                ? 'Abrir $prevName'
                                : 'Unirme a $prevName',
                          ),
                  ),
                ),
              ] else
                Center(
                  child: Column(
                    children: [
                      Container(
                        height: 190,
                        width: 190,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: yieldMint, width: 2.5),
                          color: surface1,
                        ),
                        child: const Icon(Icons.qr_code_2_rounded, size: 108, color: textMuted),
                      ),
                      const SizedBox(height: 12),
                      if (s.live) ...[
                        const Text(
                          'Escanea el QR con la cámara de tu teléfono o pega el enlace de invitación.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: textSecondary, fontSize: 12.5),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () async {
                              final data = await Clipboard.getData('text/plain');
                              final text = data?.text?.trim() ?? '';
                              if (text.isEmpty) {
                                if (context.mounted) snack(context, 'No hay ningún enlace o código en el portapapeles');
                                return;
                              }
                              ctl.text = text;
                              mode = 0;
                              updateCode(text);
                            },
                            icon: const Icon(Icons.content_paste_rounded, size: 18),
                            label: const Text('Pegar enlace o código'),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              ctl.text = 'SOFI26';
                              mode = 0;
                              updateCode('SOFI26');
                            },
                            icon: const Icon(Icons.qr_code_rounded, size: 18),
                            label: const Text('Probar con invitación de ejemplo'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ).whenComplete(ctl.dispose);
  }
}

class _RecentActivityPanel extends StatelessWidget {
  final AppStore s;
  final VoidCallback? onSeeAll;
  const _RecentActivityPanel({required this.s, this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Actividad reciente', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              if (onSeeAll != null)
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 28), padding: const EdgeInsets.symmetric(horizontal: 6)),
                  onPressed: onSeeAll,
                  child: const Text('Ver todo', style: TextStyle(color: accentPrimary, fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (s.feed.isEmpty)
            const Text('Sin movimientos todavía.', style: TextStyle(color: textMuted, fontSize: 13))
          else
            for (final a in s.feed.take(6))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      final g = s.groups.where((gr) => gr.id == a.groupId).firstOrNull;
                      if (g != null) Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(g)));
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: surface2,
                            child: Icon(a.icon, size: 15, color: _activityColor(a.type)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(a.text, style: const TextStyle(fontSize: 12.5, height: 1.3)),
                                Text('${a.group} · ${_ago(a.at)}', style: const TextStyle(color: textMuted, fontSize: 11)),
                              ],
                            ),
                          ),
                          if (a.explorerUrl != null)
                            IconButton(
                              tooltip: 'Ver TX en Solana Explorer',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              onPressed: () => SolanaWeb.openUrl(a.explorerUrl!),
                              icon: const Icon(Icons.open_in_new_rounded, size: 15, color: textMuted),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class GroupCard extends StatelessWidget {
  final Group g;
  const GroupCard(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final mine = g.maybeMember(AppStore.me)?.status ?? MStatus.invited;
    final pendingVotes = g.pendingVotesFor(AppStore.me);
    final pendingApprovals = g.pendingApprovalsFor(AppStore.me);
    final flakers = g.by(MStatus.flaked).length;

    return HoverCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(g))),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GroupGlyph(g.kind, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        g.settled != null
                            ? 'Repartido: ${usd(g.settled!.perAttendee)} c/u · ${g.protocol}'
                            : '${formatCountdown(g.date)} · ${g.protocol} ${(g.apy * 100).toStringAsFixed(1)}%',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: textSecondary, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (g.settled != null)
                  const Pill('Liquidado', textSecondary)
                else if (g.checkInOpen && mine == MStatus.paid)
                  const Pill('Confirmar llegada', statusInfo)
                else if (mine == MStatus.invited)
                  const Pill('Aporte pendiente', statusWarn)
                else
                  const Pill('Rindiendo', yieldMint),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        usd(g.vault),
                        style: tabularStyle.copyWith(
                          fontFamily: fontDisplay,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                          height: 1,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '+${usd(g.yieldEarned, 4)}',
                          style: tabularStyle.copyWith(color: yieldMint, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 24.0 * g.members.length.clamp(1, 5) + 8,
                  height: 30,
                  child: Stack(
                    children: [
                      for (var i = 0; i < g.members.length.clamp(0, 5); i++)
                        Positioned(
                          left: i * 24.0,
                          child: Avatar(
                            g.members[i].name,
                            size: 30,
                            dim: g.members[i].status == MStatus.invited,
                            // Aro transparente en pendientes: mantiene el separador al apilarse.
                            ringColor: g.members[i].status == MStatus.flaked
                                ? statusDanger
                                : (g.members[i].status == MStatus.paid || g.members[i].status == MStatus.attended ? yieldMint : Colors.transparent),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GradientProgress(value: g.members.isEmpty ? 0 : g.committed / g.members.length),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    flakers > 0 ? '${g.committed}/${g.members.length} activos · $flakers baja(s)' : '${g.committed}/${g.members.length} aportaron',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: textMuted, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                Pill('Garantía ${(g.penalty * 100).round()}%', flakers > 0 ? statusWarn : textSecondary, icon: Icons.shield_outlined),
              ],
            ),
            if (g.settled == null && (pendingVotes > 0 || pendingApprovals > 0)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (pendingVotes > 0)
                    Pill(
                      pendingVotes == 1 ? '1 votación pendiente' : '$pendingVotes votaciones pendientes',
                      accentPrimary,
                      icon: Icons.how_to_vote_outlined,
                    ),
                  if (pendingApprovals > 0)
                    Pill(
                      pendingApprovals == 1 ? '1 gasto por aprobar' : '$pendingApprovals gastos por aprobar',
                      statusWarn,
                      icon: Icons.receipt_long_outlined,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------- CREAR BOTE (STEPPER RESPONSIVO) ----------------

class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});
  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _name = TextEditingController();
  int _step = 0;
  String _kind = 'viaje', _protocol = 'Lulo', _currency = 'USDC';
  double _quota = 80, _penalty = .5;
  DateTime _date = DateTime.now().add(const Duration(days: 30));
  final Set<int> _invite = {0, 1, 2};
  bool _payNow = true;
  bool _creating = false;
  String? _nameErr;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submitLive(AppStore s) async {
    setState(() => _creating = true);
    try {
      final g = await s.createGroupLive(
        name: _name.text.trim(),
        kind: _kind,
        quota: _quota,
        penalty: _penalty,
        protocol: _protocol,
        date: _date,
        currency: _currency,
      );
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => GroupScreen(g, openInviteOnMount: true)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      snack(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final n = _invite.length + 1;
    final apy = _protocol == 'Kamino' ? .078 : .065;
    final days = daysUntil(_date).clamp(0, 9999);
    final projected = n * _quota * apy / 365 * days;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo bote')),
      body: SafeArea(
        child: ResponsiveCenter(
          maxWidth: wide ? 960 : 620,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: _wizardColumn(context, s, n, projected)),
                      const SizedBox(width: 24),
                      Expanded(flex: 5, child: _livePreviewPanel(n, projected, apy)),
                    ],
                  )
                : _wizardColumn(context, s, n, projected),
          ),
        ),
      ),
    );
  }

  Widget _wizardColumn(BuildContext context, AppStore s, int n, double projected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final (i, label) in [(0, '1. Plan'), (1, '2. Reglas'), (2, s.live ? '3. Resumen' : '3. Invitados')])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == 2 ? 0 : 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GradientProgress(value: i <= _step ? 1 : 0, height: 4),
                      const SizedBox(height: 5),
                      Text(
                        label,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: i <= _step ? textPrimary : textMuted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: SingleChildScrollView(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _step == 0
                  ? _step1()
                  : _step == 1
                  ? _step2(s, projected)
                  : _step3(n, projected),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (_step > 0) ...[
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(100, 48)),
                onPressed: _creating ? null : () => setState(() => _step--),
                child: const Text('Atrás'),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FilledButton(
                onPressed: _creating
                    ? null
                    : () {
                        if (_step == 0) {
                          if (_name.text.trim().isEmpty) return setState(() => _nameErr = 'Escribe un nombre para el bote');
                          return setState(() => _step = 1);
                        }
                        if (_step == 1) return setState(() => _step = 2);
                        if (s.live) {
                          _submitLive(s);
                          return;
                        }
                        final g = s.createGroup(
                          name: _name.text.trim(),
                          kind: _kind,
                          quota: _quota,
                          penalty: _penalty,
                          protocol: _protocol,
                          date: _date,
                          invite: [for (final i in _invite) AppStore.contacts[i]],
                          payNow: !s.walletConnected && _payNow && s.balance >= _quota,
                        );
                        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => GroupScreen(g, openInviteOnMount: true)));
                      },
                child: _creating
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                    : Text(_step < 2 ? 'Siguiente' : 'Crear bote e invitar'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _step1() => Column(
    key: const ValueKey(0),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Elige un tipo de plan', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(key: e, value: (label, icon, _)) in groupKinds.entries)
            ChoiceChip(
              avatar: Icon(icon, size: 16, color: _kind == e ? bgCanvas : textSecondary),
              label: Text(label),
              selected: _kind == e,
              onSelected: (_) => setState(() {
                _kind = e;
                if (_name.text.trim().isEmpty) _name.text = '$label con amigos';
                _nameErr = null;
              }),
            ),
        ],
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        decoration: InputDecoration(labelText: 'Nombre del bote', hintText: 'Ej. Finde en la playa', errorText: _nameErr),
        onChanged: (_) {
          if (_nameErr != null) setState(() => _nameErr = null);
        },
      ),
      const SizedBox(height: 14),
      Card(
        child: ListTile(
          leading: const Icon(Icons.event_rounded, color: yieldMint),
          title: const Text('Fecha del plan'),
          subtitle: Text(formatCountdown(_date), style: const TextStyle(color: textSecondary, fontSize: 12)),
          trailing: Text('${_date.day}/${_date.month}/${_date.year}', style: tabularStyle.copyWith(fontWeight: FontWeight.w700)),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 730)),
            );
            if (d != null) setState(() => _date = d);
          },
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        children: [
          for (final d in [7, 15, 30, 60])
            ActionChip(
              label: Text('En $d días'),
              onPressed: () => setState(() => _date = DateTime.now().add(Duration(days: d))),
            ),
        ],
      ),
    ],
  );

  Widget _step2(AppStore s, double projected) => Column(
    key: const ValueKey(1),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _section('Cuota por persona', '${usd(_quota, 0)} $_currency'),
      Wrap(
        spacing: 8,
        children: [
          for (final q in [25.0, 50.0, 100.0, 200.0])
            ChoiceChip(label: Text('\$${q.round()}'), selected: _quota == q, onSelected: (_) => setState(() => _quota = q)),
        ],
      ),
      Slider(value: _quota, min: 10, max: 500, divisions: 49, onChanged: (v) => setState(() => _quota = v)),
      if (s.live) ...[
        _section('Moneda del depósito en Solana', _currency),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'USDC', label: Text('USDC (estable)')),
              ButtonSegment(value: 'SOL', label: Text('SOL nativo')),
            ],
            selected: {_currency},
            onSelectionChanged: (v) => setState(() => _currency = v.first),
          ),
        ),
      ],
      _section('Penalización por cancelar', '${(_penalty * 100).round()}% de la cuota'),
      Slider(value: _penalty, divisions: 10, onChanged: (v) => setState(() => _penalty = v)),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: (_penalty == 0 ? statusWarn : yieldMint).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: (_penalty == 0 ? statusWarn : yieldMint).withValues(alpha: 0.25)),
        ),
        child: Text(
          _penalty == 0
              ? 'Sin penalización: cualquiera puede cancelar sin dejar garantía al grupo.'
              : 'Si alguien cancela, ${usd(_quota * _penalty)} se reparten entre quienes sí asisten.',
          style: TextStyle(color: _penalty == 0 ? statusWarn : textSecondary, fontSize: 12.5),
        ),
      ),
      _section('Estrategia de rendimiento', '+${usd(projected)} est.'),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Lulo', label: Text('Lulo · 6.5% anual')),
            ButtonSegment(value: 'Kamino', label: Text('Kamino · 7.8% anual')),
          ],
          selected: {_protocol},
          onSelectionChanged: (v) => setState(() => _protocol = v.first),
        ),
      ),
    ],
  );

  Widget _step3(int n, double projected) {
    final s = Store.of(context);
    if (s.live) {
      return Column(
        key: const ValueKey(2),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surface1,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderSubtle),
            ),
            child: const Row(
              children: [
                Icon(Icons.qr_code_2_rounded, color: yieldMint, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Al crear el bote se creará su bóveda en Solana Devnet y obtendrás un código y enlace QR para compartir por WhatsApp.',
                    style: TextStyle(color: textSecondary, fontSize: 13, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Resumen del bote', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 10),
                  _sumRow('Cuota por persona', '${usd(_quota, 0)} $_currency'),
                  _sumRow('Regla anti-cancelación', '${(_penalty * 100).round()}% (${usd(_quota * _penalty)} al grupo)'),
                  _sumRow('Estrategia', '$_protocol (${_protocol == 'Kamino' ? '7.8' : '6.5'}% anual)', color: yieldMint),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final hasFunds = !s.walletConnected && s.balance >= _quota;
    return Column(
      key: const ValueKey(2),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _section('Invitar amigos', '${_invite.length} seleccionados'),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < AppStore.contacts.length; i++)
              FilterChip(
                avatar: Avatar(AppStore.contacts[i], size: 22),
                label: Text(AppStore.contacts[i]),
                selected: _invite.contains(i),
                onSelected: (v) => setState(() => v ? _invite.add(i) : _invite.remove(i)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: SwitchListTile(
            value: _payNow && hasFunds,
            onChanged: hasFunds ? (v) => setState(() => _payNow = v) : null,
            title: Text('Aportar mi cuota al crear (${usd(_quota, 0)} USDC)', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            subtitle: Text(
              hasFunds
                  ? 'Disponible: ${usd(s.balance)} · empieza a rendir desde el segundo 1'
                  : 'Saldo insuficiente (${usd(s.balance)}). Puedes aportar luego dentro del bote.',
              style: const TextStyle(color: textSecondary, fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Resumen del bote', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 10),
                _sumRow('Meta total', '${usd(n * _quota, 0)} USDC ($n personas)'),
                _sumRow('Regla anti-cancelación', '${(_penalty * 100).round()}% (${usd(_quota * _penalty)} al grupo)'),
                _sumRow('Rendimiento estimado al día del plan', '+${usd(projected)} USDC', color: yieldMint),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _livePreviewPanel(int n, double projected, double apy) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: surface1,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: borderSubtle),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Vista previa en vivo',
          style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: heroCardGradient, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GroupGlyph(_kind, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _name.text.trim().isEmpty ? 'Tu próximo plan' : _name.text.trim(),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                        ),
                        Text(
                          '${formatCountdown(_date)} · $_protocol ${(apy * 100).toStringAsFixed(1)}% anual',
                          style: const TextStyle(color: textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(usd(n * _quota), style: tabularStyle.copyWith(fontSize: 26, fontWeight: FontWeight.w800)),
              Text('+${usd(projected)} rendimiento estimado · $n participantes', style: tabularStyle.copyWith(color: yieldMint, fontSize: 12.5)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _sumRow(String a, String b, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(a, style: const TextStyle(color: textSecondary, fontSize: 13)),
        ),
        Text(
          b,
          style: tabularStyle.copyWith(fontWeight: FontWeight.w600, fontSize: 13, color: color),
        ),
      ],
    ),
  );

  Widget _section(String t, String v) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(
      children: [
        Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const Spacer(),
        Text(
          v,
          style: tabularStyle.copyWith(color: yieldMint, fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ],
    ),
  );
}

// ---------------- ACTIVIDAD ----------------

class ActivityTab extends StatefulWidget {
  const ActivityTab({super.key});
  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final items = s.feed.where((a) {
      if (_filter == 'money') return a.type == ActivityType.deposit || a.type == ActivityType.yield || a.type == ActivityType.settlement;
      if (_filter == 'decisions') return a.type == ActivityType.vote || a.type == ActivityType.expense;
      if (_filter == 'penalties') return a.type == ActivityType.penalty;
      return true;
    }).toList();

    return SafeArea(
      child: ResponsiveCenter(
        maxWidth: 680,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Actividad', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  for (final (k, label) in [
                    ('all', 'Todo'),
                    ('money', 'Aportes y yield'),
                    ('decisions', 'Votos y gastos'),
                    ('penalties', 'Cancelaciones'),
                  ])
                    ChoiceChip(label: Text(label), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: surface1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderSubtle),
                ),
                child: const Text(
                  'Aún no hay movimientos en esta categoría.\nAquí verás aportes, votaciones y reembolsos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textSecondary, height: 1.4),
                ),
              )
            else
              for (final a in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HoverCard(
                    onTap: () {
                      final g = s.groups.where((gr) => gr.id == a.groupId).firstOrNull;
                      if (g != null) Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(g)));
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: _activityColor(a.type).withValues(alpha: 0.14),
                            child: Icon(a.icon, color: _activityColor(a.type), size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(a.text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                                const SizedBox(height: 2),
                                Text('${a.group} · ${_ago(a.at)}', style: const TextStyle(color: textMuted, fontSize: 12)),
                              ],
                            ),
                          ),
                          if (a.explorerUrl != null)
                            IconButton(
                              tooltip: 'Ver TX en Solana Explorer',
                              onPressed: () => SolanaWeb.openUrl(a.explorerUrl!),
                              icon: const Icon(Icons.open_in_new_rounded, color: accentPrimary, size: 17),
                            ),
                          if (a.groupId.isNotEmpty) const Icon(Icons.chevron_right_rounded, color: textMuted, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

Color _activityColor(ActivityType t) => switch (t) {
  ActivityType.deposit || ActivityType.yield || ActivityType.settlement => yieldMint,
  ActivityType.vote => accentPrimary,
  ActivityType.expense => statusWarn,
  ActivityType.penalty => statusDanger,
  ActivityType.info => statusInfo,
};

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'ahora';
  if (d.inHours < 1) return 'hace ${d.inMinutes} min';
  if (d.inDays < 1) return 'hace ${d.inHours} h';
  return 'hace ${d.inDays} d';
}

// ---------------- PERFIL ----------------

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final shortWallet = s.wallet.length >= 12 ? '${s.wallet.substring(0, 6)}…${s.wallet.substring(s.wallet.length - 6)}' : s.wallet;

    return SafeArea(
      child: ResponsiveCenter(
        maxWidth: 740,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Avatar(s.name, size: 64),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                          Text(s.email, style: const TextStyle(color: textSecondary, fontSize: 13)),
                          const SizedBox(height: 6),
                          Pill(s.authMethod, accentPrimary, icon: Icons.verified_user_outlined),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 12)),
                      onPressed: () => _editProfile(context, s),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Editar', style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _statTile('Botes activos', '${s.activeGroupsCount}', textPrimary),
                const SizedBox(width: 10),
                _statTile('Rendimiento', '+${usd(s.totalYield, 4)}', yieldMint),
                const SizedBox(width: 10),
                _statTile('Asistencia', '${s.reliabilityScore}%', statusInfo),
              ],
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: Text(s.custodial ? 'Cuenta SplitYield (Solana)' : 'Tu cuenta (Solana)'),
                    subtitle: Text(
                      s.live ? '$shortWallet · ${usd(s.usdcBalance)} · ${s.solBalance.toStringAsFixed(4)} SOL' : shortWallet,
                      style: monoStyle.copyWith(color: textSecondary, fontSize: 12.5),
                    ),
                    onTap: s.live && s.explorerUrl != null ? () => SolanaWeb.openUrl(s.explorerUrl!) : null,
                    trailing: IconButton(
                      tooltip: 'Copiar dirección',
                      icon: const Icon(Icons.copy_rounded, size: 19),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: s.wallet));
                        snack(context, 'Dirección copiada al portapapeles');
                      },
                    ),
                  ),
                  const Divider(indent: 52),
                  ListTile(
                    leading: const Icon(Icons.local_gas_station_outlined),
                    title: const Text('Comisión de red'),
                    trailing: const Pill('Gas \$0', yieldMint),
                  ),
                  const Divider(indent: 52),
                  const ListTile(
                    leading: Icon(Icons.lock_outline_rounded),
                    title: Text('Seguridad'),
                    trailing: Pill('Sin frases semilla', textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    value: s.faceIdPay,
                    onChanged: (v) => s.update(() => s.faceIdPay = v),
                    title: const Text('Confirmar aportes con biometría'),
                    secondary: const Icon(Icons.fingerprint_rounded),
                  ),
                  const Divider(indent: 52),
                  SwitchListTile(
                    value: s.notifDeposits,
                    onChanged: (v) => s.update(() => s.notifDeposits = v),
                    title: const Text('Avisos de aportes'),
                    secondary: const Icon(Icons.notifications_active_outlined),
                  ),
                  const Divider(indent: 52),
                  SwitchListTile(
                    value: s.notifVotes,
                    onChanged: (v) => s.update(() => s.notifVotes = v),
                    title: const Text('Avisos de votaciones'),
                    secondary: const Icon(Icons.how_to_vote_outlined),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.key_rounded),
                    title: const Text('Respaldar clave de recuperación'),
                    onTap: () => showDialog(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Clave bajo tu control'),
                        content: Text(
                          s.live
                              ? (s.custodial
                                    ? 'Tu cuenta usa una wallet custodiada cifrada en el servidor de SplitYield sobre Solana Devnet.'
                                    : 'Tu wallet externa (${s.walletProvider ?? 'Wallet'}) guarda tus claves; SplitYield nunca accede a tu frase semilla.')
                              : 'En producción puedes exportar tu clave de recuperación protegida en cualquier momento. En esta demo los fondos son simulados.',
                        ),
                        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))],
                      ),
                    ),
                  ),
                  const Divider(indent: 52),
                  ListTile(
                    leading: const Icon(Icons.code_rounded),
                    title: const Text('Código público en GitHub'),
                    onTap: () => snack(context, 'Proyecto 100% código abierto en Solana'),
                  ),
                  const Divider(indent: 52),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: statusDanger),
                    title: const Text('Cerrar sesión', style: TextStyle(color: statusDanger)),
                    onTap: () => showDialog(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('¿Cerrar sesión?'),
                        content: Text(
                          s.live
                              ? 'Tus botes y fondos en Solana Devnet quedan guardados en tu cuenta para cuando vuelvas.'
                              : 'Esta maqueta guarda tus datos solo en memoria. Si sales, se reiniciarán los botes de prueba.',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: statusDanger, foregroundColor: Colors.white),
                            onPressed: () {
                              Navigator.pop(c);
                              s.logout();
                            },
                            child: const Text('Cerrar sesión'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(String label, String val, Color color) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface1,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              val,
              maxLines: 1,
              style: tabularStyle.copyWith(fontFamily: fontDisplay, fontSize: 21, fontWeight: FontWeight.w700, color: color, letterSpacing: -0.5),
            ),
          ),
        ],
      ),
    ),
  );

  void _editProfile(BuildContext context, AppStore s) {
    final ctl = TextEditingController(text: s.name);
    var saving = false;
    String? err;
    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ModalHeader(title: 'Editar perfil'),
            const SizedBox(height: 14),
            Center(child: Avatar(s.name, size: 72)),
            const SizedBox(height: 14),
            TextField(
              controller: ctl,
              decoration: InputDecoration(labelText: 'Tu nombre o apodo', errorText: err),
              onChanged: (_) {
                if (err != null) set(() => err = null);
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!s.live) {
                          s.updateProfile(ctl.text);
                          Navigator.pop(c);
                          return;
                        }
                        set(() {
                          saving = true;
                          err = null;
                        });
                        final e = await s.saveName(ctl.text);
                        if (!c.mounted) return;
                        if (e != null) {
                          set(() {
                            saving = false;
                            err = e;
                          });
                        } else {
                          Navigator.pop(c);
                          if (context.mounted) snack(context, 'Perfil actualizado');
                        }
                      },
                child: saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                    : const Text('Guardar cambios'),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(ctl.dispose);
  }
}

/// Cifra principal del hero: centavos atenuados y unidad pequeña, como Apple Wallet.
class _HeroAmount extends StatelessWidget {
  final String value, prefix, unit;
  const _HeroAmount({required this.value, required this.prefix, required this.unit});
  @override
  Widget build(BuildContext context) {
    final dot = value.indexOf('.');
    final whole = dot < 0 ? value : value.substring(0, dot);
    final frac = dot < 0 ? '' : value.substring(dot);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text.rich(
            TextSpan(
              children: [
                if (prefix.isNotEmpty)
                  TextSpan(
                    text: prefix,
                    style: const TextStyle(color: textSecondary),
                  ),
                TextSpan(text: whole),
                TextSpan(
                  text: frac,
                  style: const TextStyle(color: textMuted),
                ),
              ],
            ),
            style: heroNumberStyle,
          ),
          const SizedBox(width: 8),
          Text(
            unit,
            style: const TextStyle(color: textSecondary, fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label, value;
  final Color valueColor;
  const _HeroStat({required this.label, required this.value, this.valueColor = textPrimary});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: textSecondary, fontSize: 12.5),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tabularStyle.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: valueColor, letterSpacing: -0.3),
      ),
    ],
  );
}

/// Acción circular con etiqueta debajo (patrón de wallets como Phantom o Apple Wallet).
class _ActionCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  const _ActionCircle({required this.icon, required this.label, required this.onTap, this.primary = false});
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SizedBox(
          width: 76,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary ? textPrimary : Colors.white.withValues(alpha: 0.07),
                  border: primary ? null : Border.all(color: borderSubtle),
                ),
                child: Icon(icon, size: 22, color: primary ? bgCanvas : textPrimary),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: textSecondary),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
