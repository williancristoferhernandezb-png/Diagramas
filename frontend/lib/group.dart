import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend_ui.dart';
import 'l10n.dart';
import 'solana_web.dart';
import 'store.dart';
import 'theme.dart';

/// Genera el link de invitación usando el dominio actual en web,
/// o el dominio por defecto en otras plataformas.
String _inviteLink(String code) {
  if (kIsWeb) {
    final base = Uri.base;
    return '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}/b/$code';
  }
  return 'https://pernil.app/b/$code';
}

void showInvite(BuildContext context, Group g) {
  final link = _inviteLink(g.code);
  showAdaptiveModal(
    context,
    builder: (c) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ModalHeader(
          title: L10n.t('Invita a ${g.name}', 'Invite to ${g.name}'),
          subtitle: L10n.t('Comparte el QR o enlace: se unen y aportan en un toque, sin gas', 'Share QR or link: join and contribute in one tap, gasless'),
        ),
        const SizedBox(height: 16),
        FakeQr(link, size: 172),
        const SizedBox(height: 14),
        SelectableText(L10n.t('Código: ${g.code}', 'Code: ${g.code}'), style: monoStyle.copyWith(fontSize: 18, letterSpacing: 3, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: surface2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderSubtle),
          ),
          child: Row(
            children: [
              GroupGlyph(g.kind, size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(L10n.t('Únete a ${g.name}', 'Join ${g.name}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text(
                      L10n.t(
                        'Aporte ${usd(g.quota, 0)} ${g.currency} · Rinde ${(g.apy * 100).toStringAsFixed(1)}% anual',
                        'Share ${usd(g.quota, 0)} ${g.currency} · ${(g.apy * 100).toStringAsFixed(1)}% APY',
                      ),
                      style: const TextStyle(color: textSecondary, fontSize: 12),
                    ),
                    SelectableText(link, style: const TextStyle(color: statusInfo, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: bgCanvas),
                onPressed: () {
                  final text = Uri.encodeComponent(L10n.t(
                    'Únete a ${g.name} en Pernil: $link (código ${g.code})',
                    'Join ${g.name} on Pernil: $link (code ${g.code})',
                  ));
                  SolanaWeb.openUrl('https://wa.me/?text=$text');
                },
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('WhatsApp'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: link));
                  snack(context, L10n.t('Enlace de invitación copiado', 'Invite link copied'));
                },
                icon: const Icon(Icons.link_rounded, size: 18),
                label: Text(L10n.t('Copiar enlace', 'Copy link')),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class GroupScreen extends StatefulWidget {
  final Group g;
  final bool openInviteOnMount;
  const GroupScreen(this.g, {super.key, this.openInviteOnMount = false});

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  int _desktopRightTab = 0; // 0: Votar, 1: Gastos, 2: Cierre

  @override
  void initState() {
    super.initState();
    if (widget.g.live) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final s = Store.of(context);
        s.refreshGroup(widget.g);
        s.refreshGroupVault(widget.g);
      });
    }
    if (widget.openInviteOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showInvite(context, widget.g);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final g = widget.g;
    final pendingVotes = g.pendingVotesFor(AppStore.me);
    final pendingExp = g.pendingApprovalsFor(AppStore.me);
    final mine = g.maybeMember(AppStore.me)?.status;
    final checkInAlert = g.settled == null && g.checkInOpen && mine == MStatus.paid ? 1 : 0;
    final splitView = MediaQuery.sizeOf(context).width >= 1024;

    final titleWidget = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GroupGlyph(g.kind, size: 32),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                g.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, letterSpacing: -0.3),
              ),
              const SizedBox(height: 1),
              Text(
                g.settled != null ? L10n.t('${g.code} · Liquidado', '${g.code} · Settled') : '${g.code} · ${formatCountdown(g.date)} · ${g.protocol}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: -0.05),
              ),
            ],
          ),
        ),
      ],
    );

    final actions = <Widget>[
      if (g.settled == null)
        IconButton(tooltip: L10n.t('Invitar amigos', 'Invite friends'), onPressed: () => showInvite(context, g), icon: const Icon(Icons.person_add_alt_rounded)),
      if (g.live)
        IconButton(
          tooltip: L10n.t('Actualizar bote', 'Refresh pot'),
          onPressed: () {
            s.refreshGroup(g);
            s.refreshGroupVault(g);
          },
          icon: const Icon(Icons.refresh_rounded),
        ),
      if (g.settled == null && (!g.live || g.isCreator))
        PopupMenuButton<String>(
          tooltip: g.live ? L10n.t('Opciones de devnet', 'Devnet options') : L10n.t('Simular demo', 'Simulate demo'),
          onSelected: (v) {
            if (v == 'ff') s.fastForward(g, 30);
            if (v == 'pay') s.simulateFriendsPay(g);
            if (v == 'more') _inviteMore(context, g);
          },
          child: Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.bolt_rounded, size: 15, color: accentPrimary),
                const SizedBox(width: 4),
                Text(
                  g.live ? 'Devnet' : 'Demo',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textPrimary),
                ),
              ],
            ),
          ),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'ff',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.fast_forward_rounded),
                title: Text(L10n.t('Simular +30 días de yield', 'Simulate +30d yield')),
              ),
            ),
            if (!g.live) ...[
              PopupMenuItem(
                value: 'pay',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.groups_rounded),
                  title: Text(L10n.t('Simular aportes de todos', 'Simulate all deposits')),
                ),
              ),
              PopupMenuItem(
                value: 'more',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_add_rounded),
                  title: Text(L10n.t('Invitar más contactos', 'Invite more contacts')),
                ),
              ),
            ],
          ],
        ),
    ];

    if (splitView) {
      return Scaffold(
        appBar: AppBar(title: titleWidget, centerTitle: false, actions: actions),
        body: ResponsiveCenter(
          maxWidth: 1240,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 420,
                child: Container(
                  decoration: BoxDecoration(
                    color: bgShell,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderSubtle),
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(20), child: PotTab(g)),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: surface1,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderSubtle),
                      ),
                      child: Row(
                        children: [
                          _desktopSeg(0, L10n.t('Votaciones', 'Votes'), pendingVotes),
                          _desktopSeg(1, L10n.t('Gastos y reembolsos', 'Expenses & refunds'), pendingExp),
                          _desktopSeg(2, L10n.t('Check-in y cierre', 'Check-in & close'), checkInAlert),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: IndexedStack(
                        index: _desktopRightTab,
                        children: [VotesTab(g, desktopInlineAction: true), ExpensesTab(g, desktopInlineAction: true), CloseTab(g)],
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

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: titleWidget,
          centerTitle: false,
          titleSpacing: 0,
          actions: actions,
          // control segmentado estilo iOS
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(52),
            child: Container(
              height: 38,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderSubtle),
              ),
              child: TabBar(
                tabAlignment: TabAlignment.fill,
                labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: surface3,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: borderSubtle),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 2))],
                ),
                labelColor: textPrimary,
                unselectedLabelColor: textSecondary,
                tabs: [
                  Tab(text: L10n.t('Bote', 'Pot')),
                  Tab(child: CountLabel(L10n.t('Votar', 'Votes'), pendingVotes)),
                  Tab(child: CountLabel(L10n.t('Gastos', 'Expenses'), pendingExp)),
                  Tab(child: CountLabel(L10n.t('Cierre', 'Close'), checkInAlert)),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(children: [PotTab(g), VotesTab(g), ExpensesTab(g), CloseTab(g)]),
      ),
    );
  }

  Widget _desktopSeg(int idx, String label, int badge) {
    final active = _desktopRightTab == idx;
    return Expanded(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _desktopRightTab = idx),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? surface3 : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: active ? borderSubtle : Colors.transparent),
              boxShadow: active ? [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 2))] : null,
            ),
            child: CountLabel(
              label,
              badge,
              style: TextStyle(fontSize: 13, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? textPrimary : textSecondary),
            ),
          ),
        ),
      ),
    );
  }

  void _inviteMore(BuildContext context, Group g) {
    final s = Store.of(context);
    final avail = AppStore.contacts.where((c) => !g.members.any((m) => m.name == c)).toList();
    if (avail.isEmpty) return snack(context, L10n.t('Ya invitaste a todos tus contactos', 'All your contacts are already invited'));
    final sel = <String>{};
    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModalHeader(title: L10n.t('Invitar contactos', 'Invite contacts'), subtitle: L10n.t('Se unirán al bote para votar y aportar', 'They will join the pot to vote and contribute')),
            const SizedBox(height: 12),
            for (final a in avail)
              CheckboxListTile(
                value: sel.contains(a),
                onChanged: (v) => set(() => v! ? sel.add(a) : sel.remove(a)),
                secondary: Avatar(a, size: 36),
                title: Text(a),
                contentPadding: EdgeInsets.zero,
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: sel.isEmpty
                    ? null
                    : () {
                        s.inviteMore(g, sel.toList());
                        Navigator.pop(c);
                      },
                child: Text(L10n.t('Invitar (${sel.length})', 'Invite (${sel.length})')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- BOTE (DEFI + ESCUDO ANTI-CANCELACIÓN) ----------------

class PotTab extends StatelessWidget {
  final Group g;
  const PotTab(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final mine = g.maybeMember(AppStore.me)?.status ?? MStatus.invited;
    final days = max(0, daysUntil(g.date));
    final dailyRate = g.dailyYieldRate();
    final estEventYield = g.yieldEarned + g.projectedYieldToEvent();
    final penaltyAmt = g.quota * g.penalty;
    final potentialAttendees = max(1, g.committed - 1);
    final bonusPerAtt = penaltyAmt / potentialAttendees;

    final vaultWhole = g.vault.floor();
    final vaultCents = ((g.vault - vaultWhole) * 100).round().toString().padLeft(2, '0');
    final yStr = g.yieldEarned.toStringAsFixed(4);
    final yPrefix = yStr.substring(0, yStr.length - 2);
    final yMicro = yStr.substring(yStr.length - 2);

    return Scrollbar(
      child: ResponsiveCenter(
        maxWidth: 680,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            OnchainVaultCard(g),
            // Vault Hero Card
            Container(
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
                      Expanded(child: Text(g.settled != null ? L10n.t('TOTAL REPARTIDO', 'TOTAL DISTRIBUTED') : L10n.t('TOTAL EN EL BOTE', 'TOTAL IN POT'), style: overlineStyle)),
                      _ProtocolPill(
                        protocol: g.protocol,
                        apy: g.apy,
                        live: g.settled == null && g.vault > 0,
                        onTap: g.settled == null && (!g.live || g.isCreator) ? () => _showProtocolSwitcher(context, s, g) : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(
                                text: '\$',
                                style: TextStyle(color: textSecondary),
                              ),
                              TextSpan(text: '$vaultWhole'),
                              TextSpan(
                                text: '.$vaultCents',
                                style: const TextStyle(color: textMuted),
                              ),
                            ],
                          ),
                          style: heroNumberStyle,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'USDC',
                          style: TextStyle(color: textSecondary, fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        '+\$$yPrefix',
                        style: tabularStyle.copyWith(color: yieldMint, fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        yMicro,
                        style: tabularStyle.copyWith(color: yieldMint.withValues(alpha: 0.55), fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          L10n.t(
                            '~${usd(dailyRate)}/día · Est. cierre +${usd(estEventYield)}',
                            '~${usd(dailyRate)}/day · Est. close +${usd(estEventYield)}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tabularStyle.copyWith(color: textSecondary, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _LegendDot(color: textPrimary, label: L10n.t('Capital ${usd(g.deposits, 0)}', 'Principal ${usd(g.deposits, 0)}')),
                      _LegendDot(color: yieldMint, label: 'Yield +${usd(g.yieldEarned)}'),
                      _LegendDot(color: statusWarn, label: L10n.t('Retenciones +${usd(g.penalties, 0)}', 'Penalties +${usd(g.penalties, 0)}')),
                      if (g.spent > 0) _LegendDot(color: statusDanger, label: L10n.t('Gastos -${usd(g.spent, 0)}', 'Expenses -${usd(g.spent, 0)}')),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GradientProgress(value: g.members.isEmpty ? 0 : g.committed / g.members.length),
                  const SizedBox(height: 8),
                  Text(
                    L10n.t(
                      '${g.committed} de ${g.members.length} cuotas de ${usd(g.quota, 0)} · ${days > 0 ? 'faltan $days días' : formatCountdown(g.date)}',
                      '${g.committed} of ${g.members.length} shares of ${usd(g.quota, 0)} · ${days > 0 ? '$days days left' : formatCountdown(g.date)}',
                    ),
                    style: const TextStyle(color: textSecondary, fontSize: 12),
                  ),
                  // Botón "Ver Vault en Explorer" en botes conectados
                  if (g.live && g.bovedaPublicKey != null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                        onPressed: () => _showVaultInfo(context, g),
                        icon: const SolanaMark(size: 14),
                        label: Text(L10n.t('Ver vault en Solana Explorer', 'View vault on Solana Explorer'), style: const TextStyle(fontSize: 13.5)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Escudo Anti-Cancelación Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: surface1,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderSubtle),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (g.penalties > 0 ? yieldMint : statusWarn).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.shield_outlined, size: 20, color: g.penalties > 0 ? yieldMint : statusWarn),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                L10n.t('Escudo anti-cancelación', 'Anti-cancel shield'),
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: -0.2),
                              ),
                            ),
                            Pill('${(g.penalty * 100).round()}%', g.penalties > 0 ? yieldMint : statusWarn),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          g.penalty == 0
                              ? L10n.t('Este bote no tiene retención por cancelación.', 'This pot has no cancellation fee.')
                              : g.penalties > 0
                              ? L10n.t('Ya hay +${usd(g.penalties)} retenidos sumando al bote de los asistentes.', '+${usd(g.penalties)} in fees already added to attendees\' pot.')
                              : L10n.t('Si alguien cancela, deja ${usd(penaltyAmt)} en el bote y cada asistente recibe ${usd(bonusPerAtt)} extra.', 'If someone cancels, ${usd(penaltyAmt)} stays in the pot (+${usd(bonusPerAtt)} per attendee).'),
                          style: const TextStyle(color: textSecondary, fontSize: 12.5, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Personal status CTA
            if (g.settled != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.celebration_rounded, color: yieldMint),
                  title: Text(L10n.t('Bote liquidado', 'Pot settled'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    L10n.t('Se repartieron ${usd(g.settled!.perAttendee)} USDC por asistente · Gas \$0', '${usd(g.settled!.perAttendee)} USDC distributed per attendee · \$0 gas'),
                    style: const TextStyle(color: textSecondary, fontSize: 12.5),
                  ),
                ),
              )
            else if (mine == MStatus.invited)
              FilledButton.icon(
                onPressed: () => _depositSheet(context, g),
                icon: const Icon(Icons.bolt_rounded),
                label: Text(L10n.t('Aportar mi cuota · ${usd(g.quota, 0)} USDC', 'Deposit my share · ${usd(g.quota, 0)} USDC')),
              )
            else if (g.settled == null && mine == MStatus.paid)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_rounded, color: yieldMint),
                  title: Text(L10n.t('Aporte asegurado', 'Share locked'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  subtitle: Text(
                    g.penalty > 0
                        ? L10n.t('Si cancelas, ${usd(penaltyAmt)} pasan al bote del grupo', 'If you cancel, ${usd(penaltyAmt)} goes to the group pot')
                        : L10n.t('Sin retención por cancelación', 'No cancellation fee'),
                    style: const TextStyle(color: textSecondary, fontSize: 12.5),
                  ),
                  trailing: TextButton(
                    onPressed: () => _confirmCancel(context, g, AppStore.me),
                    child: Text(L10n.t('Cancelar', 'Cancel'), style: const TextStyle(color: statusDanger)),
                  ),
                ),
              )
            else if (g.settled == null && mine == MStatus.attended)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.check_circle_rounded, color: statusInfo),
                  title: Text(L10n.t('Asistencia confirmada', 'Attendance confirmed'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  subtitle: Text(
                    L10n.t('Tu cuota + rendimientos están listos para el reparto en Cierre.', 'Your share + yield are ready for distribution in Close.'),
                    style: const TextStyle(color: textSecondary, fontSize: 12.5),
                  ),
                ),
              ),
            const SizedBox(height: 20),

            // Integrantes Header + Demo quick bar
            Row(
              children: [
                Text(L10n.t('Integrantes', 'Members'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${usd(g.deposits, 0)} / ${usd(g.members.length * g.quota, 0)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tabularStyle.copyWith(color: textSecondary, fontSize: 12.5),
                  ),
                ),
                if (!g.live && g.settled == null && g.by(MStatus.invited).isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 8)),
                    onPressed: () => s.simulateFriendsPay(g),
                    child: Text(L10n.t('Todos aportan', 'All deposit'), style: const TextStyle(color: accentPrimary, fontSize: 12)),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            for (final m in g.members)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    child: Row(
                      children: [
                        Avatar(
                          m.name,
                          size: 38,
                          dim: m.status == MStatus.flaked || m.status == MStatus.invited,
                          ringColor: switch (m.status) {
                            MStatus.paid => yieldMint,
                            MStatus.attended => statusInfo,
                            MStatus.flaked => statusDanger,
                            MStatus.invited => null,
                          },
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.id == AppStore.me ? L10n.t('${m.name} (tú)', '${m.name} (you)') : m.name,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                switch (m.status) {
                                  MStatus.invited => L10n.t('Pendiente de aportar', 'Pending deposit'),
                                  MStatus.paid => L10n.t('Aportó · rindiendo', 'Deposited · earning'),
                                  MStatus.flaked => L10n.t('Canceló · su retención va al bote', 'Cancelled · fee in pot'),
                                  MStatus.attended => L10n.t('Llegó', 'Checked in'),
                                },
                                style: TextStyle(
                                  color: switch (m.status) {
                                    MStatus.invited => statusWarn,
                                    MStatus.flaked => statusDanger,
                                    MStatus.attended => statusInfo,
                                    MStatus.paid => textSecondary,
                                  },
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          switch (m.status) {
                            MStatus.invited => '\$0.00',
                            MStatus.paid || MStatus.attended => '+${usd(g.quota)}',
                            MStatus.flaked => '+${usd(g.quota * g.penalty)}',
                          },
                          style: tabularStyle.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: switch (m.status) {
                              MStatus.invited => textMuted,
                              MStatus.paid || MStatus.attended => yieldMint,
                              MStatus.flaked => statusWarn,
                            },
                          ),
                        ),
                        if (m.id != AppStore.me && m.status == MStatus.paid && g.settled == null && (!g.live || (g.isCreator && g.checkInOpen))) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: g.live ? L10n.t('Marcar ausencia', 'Mark absent') : L10n.t('Simular cancelación', 'Simulate cancel'),
                            icon: const Icon(Icons.person_off_outlined, size: 18, color: textMuted),
                            onPressed: () => _confirmCancel(context, g, m.id),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (g.settled == null && (!g.live || g.isCreator))
              OutlinedButton.icon(
                onPressed: () => s.fastForward(g, 30),
                icon: const Icon(Icons.fast_forward_rounded, size: 18),
                label: Text(L10n.t('Simular +30 días de rendimiento', 'Simulate +30d yield')),
              ),
          ],
        ),
      ),
    );
  }

  void _showProtocolSwitcher(BuildContext context, AppStore s, Group g) {
    showAdaptiveModal(
      context,
      builder: (c) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ModalHeader(
            title: L10n.t('Estrategia de rendimiento', 'Yield strategy'),
            subtitle: L10n.t('El bote invierte los USDC automáticamente en Solana', 'The pot auto-invests USDC on Solana'),
          ),
          const SizedBox(height: 14),
          for (final (name, apy, desc) in [
            ('Lulo', L10n.t('6.5% anual', '6.5% APY'), L10n.t('Agregador de liquidez conservador · liquidez instantánea', 'Conservative liquidity aggregator · instant liquidity')),
            ('Kamino', L10n.t('7.8% anual', '7.8% APY'), L10n.t('Bóveda automatizada en USDC · mayor rendimiento', 'Automated USDC vault · higher yield')),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HoverCard(
                borderColor: g.protocol == name ? yieldMint : borderSubtle,
                onTap: () {
                  s.setProtocol(g, name);
                  Navigator.pop(c);
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: (name == 'Lulo' ? accentPrimary : yieldMint).withValues(alpha: 0.16),
                        child: Text(
                          name[0],
                          style: TextStyle(fontWeight: FontWeight.w800, color: name == 'Lulo' ? accentPrimary : yieldMint),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                            Text(desc, style: const TextStyle(color: textSecondary, fontSize: 12)),
                          ],
                        ),
                      ),
                      Pill(apy, yieldMint),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProtocolPill extends StatelessWidget {
  final String protocol;
  final double apy;
  final bool live;
  final VoidCallback? onTap;
  const _ProtocolPill({required this.protocol, required this.apy, required this.live, this.onTap});

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.30),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (live)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: const BoxDecoration(color: yieldMint, shape: BoxShape.circle),
                ),
              Text(
                L10n.t('$protocol · ${(apy * 100).toStringAsFixed(1)}% anual', '$protocol · ${(apy * 100).toStringAsFixed(1)}% APY'),
                style: tabularStyle.copyWith(color: yieldMint, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
              if (onTap != null) ...[const SizedBox(width: 3), const Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: textSecondary)],
            ],
          ),
        ),
      ),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: tabularStyle.copyWith(color: textSecondary, fontSize: 11.5)),
    ],
  );
}

void _depositSheet(BuildContext context, Group g) {
  final s = Store.of(context);
  final live = g.live;
  var method = 0; // En demo: 0=Saldo, 1=QR, 2=Tarjeta. En vivo: 0=Directo (wallet o saldo), 1=Enlace Solana Pay
  var sending = false;
  var loadingLink = false;
  var toppingUp = false;
  String? payErr;
  String? payUrl;
  String? payRef;
  String? payDisplay;
  Timer? pollTimer;
  var checkingPay = false;
  final isUSDC = g.currency == 'USDC';

  void stopPoll() {
    pollTimer?.cancel();
    pollTimer = null;
  }

  showAdaptiveModal(
    context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final solCost = g.quota * s.solPerUsd;
        final estYield = g.quota * g.apy / 365 * max(0, daysUntil(g.date));
        final demoShort = !live && s.balance < g.quota;
        final liveShort = live && (isUSDC ? s.usdcBalance + 1e-9 < g.quota : s.solBalance + 1e-9 < solCost);
        final walletShortGas = live && s.walletConnected && s.solBalance < 0.0005;
        final short = live ? (liveShort || walletShortGas) : demoShort;

        Future<void> checkLinkNow({bool manual = false}) async {
          if (payRef == null || checkingPay || !c.mounted) return;
          if (manual) set(() => checkingPay = true);
          final ok = await s.checkPayLink(g, payRef!);
          if (!c.mounted) return;
          if (ok) {
            stopPoll();
            Navigator.pop(c);
            if (context.mounted) snack(context, L10n.t('Aporte confirmado en Solana · ya rinde en ${g.protocol}', 'Deposit confirmed on Solana · earning in ${g.protocol}'));
            return;
          }
          if (manual) {
            set(() => checkingPay = false);
            if (context.mounted) snack(context, L10n.t('Aún no vemos el pago en la red. Si ya pagaste, espera unos segundos.', 'Payment not seen on-chain yet. Wait a few seconds if you already paid.'));
          }
        }

        Future<void> ensurePayLink() async {
          if (payUrl != null || loadingLink) return;
          set(() {
            loadingLink = true;
            payErr = null;
          });
          try {
            final res = await s.createPayLink(g);
            if (!c.mounted) return;
            set(() {
              payUrl = res['url'] as String?;
              payRef = res['reference'] as String?;
              payDisplay = res['display'] as String?;
              loadingLink = false;
            });
            stopPoll();
            pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => checkLinkNow());
          } catch (e) {
            if (!c.mounted) return;
            set(() {
              loadingLink = false;
              payErr = e.toString();
            });
          }
        }

        final walletPreview = s.wallet.length >= 10
            ? '${s.wallet.substring(0, 6)}…${s.wallet.substring(s.wallet.length - 4)}'
            : s.wallet;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModalHeader(
              title: L10n.t('Aportar ${isUSDC ? '${usd(g.quota, 0)} USDC' : '${solCost.toStringAsFixed(4)} SOL'}', 'Deposit ${isUSDC ? '${usd(g.quota, 0)} USDC' : '${solCost.toStringAsFixed(4)} SOL'}'),
              subtitle: L10n.t('Para ${g.name} · invierte en ${g.protocol}', 'For ${g.name} · invested in ${g.protocol}'),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: surface1,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.trending_up_rounded, size: 16, color: yieldMint),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          L10n.t(
                            'Si asistes: recuperas tu cuota + ~${usd(estYield)} de rendimiento + retenciones',
                            'If you attend: get your share + ~${usd(estYield)} yield + fees',
                          ),
                          style: const TextStyle(fontSize: 12.5, color: textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.shield_outlined, size: 16, color: statusWarn),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          L10n.t(
                            'Si cancelas: ${usd(g.quota * (1 - g.penalty))} vuelven a ti · ${usd(g.quota * g.penalty)} van al grupo',
                            'If you cancel: ${usd(g.quota * (1 - g.penalty))} back to you · ${usd(g.quota * g.penalty)} to pot',
                          ),
                          style: const TextStyle(fontSize: 12.5, color: textSecondary),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (live) ...[
              for (final (i, title, sub, icon) in [
                if (s.walletConnected)
                  (
                    0,
                    L10n.t('Wallet conectada (${s.walletProvider ?? 'Wallet'})', 'Connected wallet (${s.walletProvider ?? 'Wallet'})'),
                    '${isUSDC ? L10n.t('${usd(s.usdcBalance)} disp.', '${usd(s.usdcBalance)} avail.') : '${s.solBalance.toStringAsFixed(4)} SOL'} · $walletPreview',
                    Icons.account_balance_wallet_rounded,
                  )
                else
                  (
                    0,
                    L10n.t('Saldo Pernil', 'Pernil balance'),
                    L10n.t('Disponible ${usd(s.usdcBalance)} · ${s.solBalance.toStringAsFixed(3)} SOL', 'Available ${usd(s.usdcBalance)} · ${s.solBalance.toStringAsFixed(3)} SOL'),
                    Icons.account_balance_wallet_outlined,
                  ),
                (1, L10n.t('Enlace de cobro (Solana Pay QR)', 'Payment link (Solana Pay QR)'), L10n.t('Paga desde Phantom, Solflare u otra app', 'Pay from Phantom, Solflare or other app'), Icons.qr_code_rounded),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HoverCard(
                    borderColor: method == i ? yieldMint : borderSubtle,
                    onTap: sending
                        ? null
                        : () {
                            set(() {
                              method = i;
                              payErr = null;
                            });
                            if (i == 1) ensurePayLink();
                          },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Icon(icon, color: method == i ? yieldMint : textSecondary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                                Text(sub, style: tabularStyle.copyWith(color: textSecondary, fontSize: 12)),
                              ],
                            ),
                          ),
                          Icon(
                            method == i ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            color: method == i ? yieldMint : textMuted,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (method == 0 && short)
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(color: statusWarn.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          walletShortGas
                              ? L10n.t('Necesitas un poco de SOL para firmar la transacción.', 'You need a little SOL to sign the transaction.')
                              : L10n.t('Saldo insuficiente en Devnet para cubrir la cuota.', 'Insufficient Devnet balance for this share.'),
                          style: const TextStyle(color: statusWarn, fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: toppingUp
                            ? null
                            : () async {
                                set(() => toppingUp = true);
                                final curr = walletShortGas ? 'SOL' : g.currency;
                                final e = await s.requestFaucet(curr);
                                if (!c.mounted) return;
                                set(() {
                                  toppingUp = false;
                                  if (e != null) payErr = e;
                                });
                              },
                        child: Text(
                          toppingUp ? L10n.t('Enviando…', 'Sending…') : '+ Faucet ${walletShortGas ? 'SOL' : g.currency}',
                          style: const TextStyle(color: yieldMint, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              if (method == 1) ...[
                if (loadingLink)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (payUrl != null) ...[
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: FakeQr(payUrl!, size: 156),
                    ),
                  ),
                  Center(
                    child: Text(
                      L10n.t('Escanea para pagar ${payDisplay ?? ''} · verificando automáticamente…', 'Scan to pay ${payDisplay ?? ''} · auto-checking…'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: textSecondary, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: payUrl!));
                            snack(context, L10n.t('Enlace Solana Pay copiado', 'Solana Pay link copied'));
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: Text(L10n.t('Copiar enlace', 'Copy link')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => SolanaWeb.openDeepLink(payUrl!),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: Text(L10n.t('Abrir wallet', 'Open wallet')),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ] else ...[
              for (final (i, title, sub, icon) in [
                (0, L10n.t('Saldo Pernil', 'Pernil balance'), L10n.t('Disponible ${usd(s.balance)}', 'Available ${usd(s.balance)}'), Icons.account_balance_wallet_outlined),
                (1, L10n.t('Otra wallet (QR)', 'Other wallet (QR)'), L10n.t('Desde Phantom, Solflare u otra app', 'From Phantom, Solflare or other app'), Icons.qr_code_rounded),
                (2, L10n.t('Tarjeta de débito o crédito', 'Debit or credit card'), L10n.t('Paga directo y deposita en USDC', 'Pay directly and deposit in USDC'), Icons.credit_card_rounded),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HoverCard(
                    borderColor: method == i ? yieldMint : borderSubtle,
                    onTap: () => set(() => method = i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Icon(icon, color: method == i ? yieldMint : textSecondary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                                Text(sub, style: tabularStyle.copyWith(color: textSecondary, fontSize: 12)),
                              ],
                            ),
                          ),
                          Icon(
                            method == i ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            color: method == i ? yieldMint : textMuted,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (method == 1)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: FakeQr('solana:vault-${g.code}?amount=${g.quota}', size: 140),
                  ),
                ),
              if (method == 0 && short)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: statusWarn.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(L10n.t('Saldo insuficiente para cubrir la cuota.', 'Insufficient balance for this share.'), style: const TextStyle(color: statusWarn, fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: () {
                          s.addFunds(g.quota);
                          set(() {});
                        },
                        child: Text(L10n.t('+ Recargar ${usd(g.quota, 0)}', '+ Top up ${usd(g.quota, 0)}'), style: const TextStyle(color: yieldMint, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
            ],
            if (payErr != null) ...[
              const SizedBox(height: 8),
              Text(payErr!, style: const TextStyle(color: statusDanger, fontSize: 12.5)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Text(live ? L10n.t('Red: Solana Devnet', 'Network: Solana Devnet') : L10n.t('Red: Solana', 'Network: Solana'), style: const TextStyle(color: textMuted, fontSize: 12)),
                const Spacer(),
                Text(
                  live ? (s.walletConnected ? 'Gas: ~0.000005 SOL' : L10n.t('Comisión cubierta por Pernil', 'Fee covered by Pernil')) : L10n.t('Sin frases semilla · Gas \$0', 'No seed phrases · \$0 gas'),
                  style: const TextStyle(color: textSecondary, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (live && method == 1)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: checkingPay
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                      : const Icon(Icons.verified_rounded, size: 19),
                  label: Text(checkingPay ? L10n.t('Verificando en Solana…', 'Checking on Solana…') : L10n.t('Ya pagué · Verificar', 'I paid · Verify')),
                  onPressed: payRef == null || checkingPay ? null : () => checkLinkNow(manual: true),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: Icon(
                    sending
                        ? Icons.hourglass_top_rounded
                        : (live
                              ? (s.walletConnected ? Icons.send_rounded : Icons.bolt_rounded)
                              : (s.faceIdPay ? Icons.fingerprint_rounded : Icons.check_rounded)),
                    size: 19,
                  ),
                  label: Text(
                    sending
                        ? L10n.t('Procesando en Solana…', 'Processing on Solana…')
                        : (live
                              ? (s.walletConnected
                                    ? L10n.t('Firmar y aportar con ${s.walletProvider ?? "Wallet"}', 'Sign & deposit with ${s.walletProvider ?? "Wallet"}')
                                    : L10n.t('Aportar ${isUSDC ? '${usd(g.quota, 0)} USDC' : '${solCost.toStringAsFixed(4)} SOL'}', 'Deposit ${isUSDC ? '${usd(g.quota, 0)} USDC' : '${solCost.toStringAsFixed(4)} SOL'}'))
                              : (s.faceIdPay ? L10n.t('Confirmar ${usd(g.quota, 0)} con biometría', 'Confirm ${usd(g.quota, 0)} with biometrics') : L10n.t('Confirmar aporte · ${usd(g.quota, 0)}', 'Confirm deposit · ${usd(g.quota, 0)}'))),
                  ),
                  onPressed: sending || (method == 0 && short)
                      ? null
                      : () async {
                          if (live) {
                            set(() {
                              sending = true;
                              payErr = null;
                            });
                            final err = s.walletConnected ? await s.payWithWallet(g) : await s.payCustodial(g);
                            if (!c.mounted) return;
                            if (err == null) {
                              Navigator.pop(c);
                              if (context.mounted) snack(context, L10n.t('Aporte confirmado en Solana · ya rinde en ${g.protocol}', 'Deposit confirmed on Solana · earning in ${g.protocol}'));
                            } else {
                              set(() {
                                sending = false;
                                payErr = err;
                              });
                            }
                            return;
                          }
                          if (s.faceIdPay && !await biometric(c, L10n.t('Aportar ${usd(g.quota, 0)} USDC al bote', 'Deposit ${usd(g.quota, 0)} USDC to pot'))) return;
                          if (method != 0) s.addFunds(g.quota);
                          s.deposit(g);
                          if (c.mounted) Navigator.pop(c);
                          if (context.mounted) snack(context, L10n.t('Aporte confirmado. Ya está rindiendo en ${g.protocol}.', 'Deposit confirmed. Earning in ${g.protocol}.'));
                        },
                ),
              ),
          ],
        );
      },
    ),
  ).whenComplete(stopPoll);
}

void _showVaultInfo(BuildContext context, Group g) {
  final s = Store.of(context);
  showDialog(
    context: context,
    builder: (c) {
      return FutureBuilder<Map<String, dynamic>>(
        future: s.api.vault(g.code),
        builder: (ctx, snap) {
          final data = snap.data;
          final loading = snap.connectionState != ConnectionState.done;
          final hasError = snap.hasError;
          final address = (data?['address'] as String?) ?? g.bovedaPublicKey ?? '...';
          final ready = data?['ready'] == true;
          final balance = (data?['balance'] as num?)?.toDouble() ?? g.onchainVault ?? 0.0;
          final explorerUrl = 'https://explorer.solana.com/address/$address?cluster=devnet';

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.account_balance_rounded, color: accentPrimary, size: 22),
                const SizedBox(width: 8),
                Text(L10n.t('Bóveda del bote', 'Pot vault'), style: const TextStyle(fontSize: 17)),
              ],
            ),
            content: SizedBox(
              width: 400,
              child: loading
                  ? const Center(
                      child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (hasError ? statusWarn : yieldMint).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                hasError ? Icons.cloud_off_rounded : Icons.check_circle,
                                color: hasError ? statusWarn : yieldMint,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  hasError
                                      ? L10n.t('No se pudo consultar la red ahora', 'Could not query network right now')
                                      : (ready ? L10n.t('Bóveda activa en Solana Devnet', 'Vault active on Solana Devnet') : L10n.t('Bóveda lista (se activa en el primer pago)', 'Vault ready (activates on first deposit)')),
                                  style: TextStyle(
                                    color: hasError ? statusWarn : yieldMint,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          L10n.t('Dirección en Solana', 'Solana address'),
                          style: const TextStyle(color: textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: address));
                            snack(context, L10n.t('Dirección copiada', 'Address copied'));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(8)),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(address, style: monoStyle.copyWith(fontSize: 11.5), overflow: TextOverflow.ellipsis),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.copy_rounded, size: 14, color: textSecondary),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          L10n.t('Balance on-chain del bote', 'On-chain pot balance'),
                          style: const TextStyle(color: textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          g.currency == 'SOL' ? '${balance.toStringAsFixed(6)} SOL' : '\$${balance.toStringAsFixed(2)} USDC',
                          style: tabularStyle.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(L10n.t('Cerrar', 'Close'))),
              if (address != '...')
                FilledButton.icon(
                  onPressed: () => SolanaWeb.openUrl(explorerUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text(L10n.t('Ver en Solana Explorer', 'View on Solana Explorer')),
                ),
            ],
          );
        },
      );
    },
  );
}

void _confirmCancel(BuildContext context, Group g, String uid) {
  final s = Store.of(context);
  final m = g.member(uid);
  final self = uid == AppStore.me;
  final refundAmount = g.quota * (1 - g.penalty);
  final penaltyAmount = g.quota * g.penalty;
  final solRefund = refundAmount * s.solPerUsd;
  final isUSDC = g.currency == 'USDC';

  showDialog(
    context: context,
    builder: (c) {
      bool processing = false;
      return StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(
            self
                ? L10n.t('¿Cancelar tu asistencia?', 'Cancel your attendance?')
                : (g.live ? L10n.t('Marcar ausencia de ${m.name}', 'Mark ${m.name} absent') : L10n.t('Simular: ${m.name} cancela', 'Simulate: ${m.name} cancels')),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                L10n.t(
                  'Retención: ${usd(penaltyAmount)} pasan al bote de quienes sí asisten.\n'
                  'Devolución: ${usd(refundAmount)} ${self ? 'vuelven a tu saldo' : 'vuelven a ${m.name}'}.',
                  'Fee: ${usd(penaltyAmount)} stays in the pot for attendees.\n'
                  'Refund: ${usd(refundAmount)} ${self ? 'returns to your balance' : 'returns to ${m.name}'}.',
                ),
              ),
              if (g.live) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: yieldMint.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: yieldMint.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.swap_horiz_rounded, color: yieldMint, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isUSDC
                              ? L10n.t('Se devolverán ${refundAmount.toStringAsFixed(2)} USDC desde la bóveda del bote.', '${refundAmount.toStringAsFixed(2)} USDC will be refunded from the pot vault.')
                              : L10n.t('Se devolverán ${solRefund.toStringAsFixed(4)} SOL desde la bóveda del bote.', '${solRefund.toStringAsFixed(4)} SOL will be refunded from the pot vault.'),
                          style: const TextStyle(fontSize: 12.5, color: yieldMint),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (processing) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 8),
                    Text(L10n.t('Procesando reembolso en Solana...', 'Processing refund on Solana...'), style: const TextStyle(fontSize: 12.5, color: textSecondary)),
                  ],
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: processing ? null : () => Navigator.pop(c), child: Text(L10n.t('Volver', 'Back'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: statusDanger, foregroundColor: Colors.white),
              onPressed: processing
                  ? null
                  : () async {
                      if (g.live) {
                        set(() => processing = true);
                        final err = await s.cancelAsync(g, uid);
                        if (!c.mounted) return;
                        Navigator.pop(c);
                        if (context.mounted) {
                          if (err != null) {
                            snack(context, err);
                          } else {
                            final amountLabel = isUSDC ? '${refundAmount.toStringAsFixed(2)} USDC' : '${solRefund.toStringAsFixed(4)} SOL';
                            snack(context, L10n.t('Cancelación confirmada · Reembolso de $amountLabel enviado', 'Cancellation confirmed · $amountLabel refund sent'));
                          }
                        }
                      } else {
                        final err = s.cancel(g, uid);
                        Navigator.pop(c);
                        if (err != null && context.mounted) snack(context, err);
                      }
                    },
              child: Text(processing ? L10n.t('Procesando...', 'Processing...') : L10n.t('Cancelar asistencia', 'Cancel attendance')),
            ),
          ],
        ),
      );
    },
  );
}

// ---------------- VOTAR (POLLAR) ----------------

class VotesTab extends StatelessWidget {
  final Group g;
  final bool desktopInlineAction;
  const VotesTab(this.g, {super.key, this.desktopInlineAction = false});

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final openPolls = g.polls.where((p) => !p.closed).toList()
      ..sort((a, b) => (a.voteOf(AppStore.me) == null ? 0 : 1).compareTo(b.voteOf(AppStore.me) == null ? 0 : 1));
    final closedPolls = g.polls.where((p) => p.closed).toList();

    return Stack(
      children: [
        Scrollbar(
          child: ResponsiveCenter(
            maxWidth: 720,
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 16, 20, desktopInlineAction ? 30 : 100),
              children: [
                if (desktopInlineAction && g.settled == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            L10n.t('Votaciones rápidas (Pollar)', 'Quick votes (Pollar)'),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                          onPressed: () => _newPoll(context, g),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(L10n.t('Nueva votación', 'New vote'), style: const TextStyle(fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                if (g.polls.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: surface1,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderSubtle),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.how_to_vote_outlined, size: 36, color: textMuted),
                        const SizedBox(height: 10),
                        Text(
                          L10n.t(
                            'Aún no hay votaciones en este bote.\nDecidan destino, fecha o restaurante en 1 toque.',
                            'No votes in this pot yet.\nDecide destination, date or venue in 1 tap.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: textSecondary),
                        ),
                        if (g.settled == null) ...[
                          const SizedBox(height: 14),
                          FilledButton(onPressed: () => _newPoll(context, g), child: Text(L10n.t('Crear primera votación', 'Create first vote'))),
                        ],
                      ],
                    ),
                  )
                else ...[
                  if (openPolls.isNotEmpty) ...[_groupHeader(L10n.t('Abiertas', 'Open'), openPolls.length), for (final p in openPolls) _pollCard(context, s, p)],
                  if (closedPolls.isNotEmpty) ...[
                    _groupHeader(L10n.t('Cerradas', 'Closed'), closedPolls.length),
                    for (final p in closedPolls) _pollCard(context, s, p),
                  ],
                ],
              ],
            ),
          ),
        ),
        if (!desktopInlineAction && g.settled == null)
          Positioned(
            right: 20,
            bottom: 20,
            child: FloatingActionButton.extended(
              heroTag: 'poll',
              onPressed: () => _newPoll(context, g),
              icon: const Icon(Icons.how_to_vote_rounded),
              label: Text(L10n.t('Nueva votación', 'New vote')),
            ),
          ),
      ],
    );
  }

  Widget _groupHeader(String title, int count) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 6, left: 4),
    child: Text('${title.toUpperCase()}  ·  $count', style: overlineStyle),
  );

  Widget _pollCard(BuildContext context, AppStore s, Poll p) {
    final author = g.maybeMember(p.authorId);
    final votedMembers = g.members.where((m) => p.voteOf(m.id) != null).length;
    final myVoteMissing = !p.closed && p.voteOf(AppStore.me) == null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(p.question, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3)),
                  ),
                  const SizedBox(width: 10),
                  if (p.closed)
                    Pill(p.isTie ? L10n.t('Empate', 'Tie') : L10n.t('Cerrada', 'Closed'), p.isTie ? statusWarn : textSecondary)
                  else if (myVoteMissing)
                    Pill(L10n.t('Tu voto falta', 'Vote needed'), statusWarn)
                  else
                    Pill(L10n.t('Abierta', 'Open'), yieldMint),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (author != null) ...[Avatar(author.name, size: 18), const SizedBox(width: 6)],
                  Expanded(
                    child: Text(
                      L10n.t(
                        '${author != null ? '${author.name} · ' : ''}$votedMembers/${g.members.length} votaron',
                        '${author != null ? '${author.name} · ' : ''}$votedMembers/${g.members.length} voted',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tabularStyle.copyWith(color: textMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < p.options.length; i++) _option(context, s, p, i),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text('${p.total} ${p.total == 1 ? L10n.t('voto', 'vote') : L10n.t('votos', 'votes')}', style: tabularStyle.copyWith(color: textMuted, fontSize: 12)),
                  const SizedBox(width: 10),
                  if (!p.closed && g.settled == null)
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () async {
                            if (p.total == 0 || p.isTie || votedMembers < g.members.length) {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: Text(L10n.t('¿Cerrar votación?', 'Close vote?')),
                                  content: Text(
                                    p.total == 0
                                        ? L10n.t('Nadie ha votado todavía.', 'No one has voted yet.')
                                        : p.isTie
                                        ? L10n.t('Actualmente hay un empate entre ${p.winners.map((w) => w.text).join(' y ')}.', 'Currently tied between ${p.winners.map((w) => w.text).join(' and ')}.')
                                        : L10n.t('Aún faltan ${g.members.length - votedMembers} por votar.', '${g.members.length - votedMembers} haven\'t voted yet.'),
                                  ),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L10n.t('Seguir abierta', 'Keep open'))),
                                    FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L10n.t('Cerrar ahora', 'Close now'))),
                                  ],
                                ),
                              );
                              if (ok != true) return;
                            }
                            HapticFeedback.mediumImpact();
                            s.closePoll(g, p);
                          },
                          child: Text(L10n.t('Cerrar votación', 'Close vote')),
                        ),
                      ),
                    ),
                  if (p.closed && p.total > 0)
                    Expanded(
                      child: Text(
                        p.isTie ? L10n.t('Empate: ${p.winners.map((w) => w.text).join(' · ')}', 'Tie: ${p.winners.map((w) => w.text).join(' · ')}') : L10n.t('Ganó ${p.winner.text}', 'Won: ${p.winner.text}'),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: p.isTie ? statusWarn : yieldMint),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(BuildContext context, AppStore s, Poll p, int i) {
    final o = p.options[i];
    final frac = p.total == 0 ? 0.0 : o.voters.length / p.total;
    final mine = o.voters.contains(AppStore.me);
    final win = p.closed && p.maxVotes > 0 && o.voters.length == p.maxVotes;
    final dimmed = p.closed && !win;
    final voterMembers = [
      for (final id in o.voters)
        if (g.maybeMember(id) != null) g.maybeMember(id)!,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: dimmed ? 0.55 : 1,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: p.closed
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    s.vote(p, i);
                  },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 50),
                decoration: BoxDecoration(
                  color: mine && !p.closed ? yieldMint.withValues(alpha: 0.06) : surface2.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: win
                        ? yieldMint
                        : mine && !p.closed
                        ? yieldMint
                        : borderSubtle,
                    width: (win || (mine && !p.closed)) ? 1.6 : 1,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (_, box) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 380),
                          curve: Curves.easeOutCubic,
                          width: box.maxWidth * frac,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: win
                                  ? [solGreen.withValues(alpha: 0.30), solGreen.withValues(alpha: 0.18)]
                                  : [solPurple.withValues(alpha: 0.34), const Color(0xFF6E7CFF).withValues(alpha: 0.22)],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        child: Row(
                          children: [
                            if (win)
                              const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: Icon(Icons.emoji_events_rounded, color: yieldMint, size: 18),
                              )
                            else if (!p.closed)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Icon(
                                  mine ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                  color: mine ? yieldMint : textMuted,
                                  size: 18,
                                ),
                              ),
                            Expanded(
                              child: Text(o.text, style: TextStyle(fontSize: 13.5, fontWeight: (mine || win) ? FontWeight.w600 : FontWeight.w500)),
                            ),
                            if (voterMembers.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              for (final m in voterMembers.take(3)) Padding(padding: const EdgeInsets.only(left: 2), child: Avatar(m.name, size: 19)),
                            ],
                            if (p.total > 0) ...[
                              const SizedBox(width: 8),
                              Text('${(frac * 100).round()}%', style: tabularStyle.copyWith(fontWeight: FontWeight.w700, fontSize: 13)),
                            ],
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

  void _newPoll(BuildContext context, Group g) {
    final s = Store.of(context);
    final q = TextEditingController();
    final opts = [TextEditingController(), TextEditingController()];
    String? err;
    String? selectedPreset;

    final presets = {
      L10n.t('¿Dónde cenamos?', 'Where for dinner?'): [L10n.t('Tacos', 'Tacos'), L10n.t('Sushi', 'Sushi'), L10n.t('Pizza', 'Pizza')],
      L10n.t('¿Qué día salimos?', 'Which day?'): [L10n.t('Viernes', 'Friday'), L10n.t('Sábado', 'Saturday'), L10n.t('Domingo', 'Sunday')],
      L10n.t('¿Cómo vamos?', 'How do we go?'): [L10n.t('Uber compartido', 'Shared Uber'), L10n.t('Auto propio', 'Own car'), L10n.t('Transporte público', 'Public transit')],
    };

    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModalHeader(title: L10n.t('Nueva votación', 'New vote'), subtitle: L10n.t('El grupo decide rápido en un toque', 'Group decides in one tap')),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in presets.entries)
                  ChoiceChip(
                    label: Text(entry.key),
                    selected: selectedPreset == entry.key,
                    onSelected: (_) {
                      set(() {
                        selectedPreset = entry.key;
                        q.text = entry.key.replaceFirst(RegExp(r'^[^\s]+\s'), '');
                        while (opts.length < entry.value.length) {
                          opts.add(TextEditingController());
                        }
                        for (var i = 0; i < entry.value.length; i++) {
                          opts[i].text = entry.value[i];
                        }
                        err = null;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: q,
              decoration: InputDecoration(labelText: L10n.t('Pregunta', 'Question'), hintText: L10n.t('Ej. ¿Qué actividad reservamos?', 'e.g. What activity should we book?')),
              onChanged: (_) => set(() => err = null),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < opts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: opts[i],
                        decoration: InputDecoration(hintText: L10n.t('Opción ${i + 1}', 'Option ${i + 1}')),
                        onChanged: (_) => set(() => err = null),
                      ),
                    ),
                    if (opts.length > 2)
                      IconButton(
                        tooltip: L10n.t('Quitar opción', 'Remove option'),
                        icon: const Icon(Icons.close_rounded, size: 18, color: textMuted),
                        onPressed: () {
                          final removed = opts.removeAt(i);
                          removed.dispose();
                          set(() {});
                        },
                      ),
                  ],
                ),
              ),
            if (opts.length < 5)
              TextButton.icon(
                onPressed: () => set(() => opts.add(TextEditingController())),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(L10n.t('Agregar opción', 'Add option')),
              ),
            if (err != null) ...[const SizedBox(height: 6), Text(err!, style: const TextStyle(color: statusDanger, fontSize: 12.5))],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final o = opts.map((e) => e.text.trim()).where((e) => e.isNotEmpty).toSet().toList();
                  if (q.text.trim().isEmpty || o.length < 2) {
                    return set(() => err = L10n.t('Escribe una pregunta y al menos 2 opciones distintas', 'Enter a question and at least 2 distinct options'));
                  }
                  s.createPoll(g, q.text.trim(), o);
                  Navigator.pop(c);
                },
                child: Text(L10n.t('Publicar votación', 'Post vote')),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      q.dispose();
      for (final o in opts) {
        o.dispose();
      }
    });
  }
}

// ---------------- GASTOS Y REEMBOLSOS ----------------

class ExpensesTab extends StatefulWidget {
  final Group g;
  final bool desktopInlineAction;
  const ExpensesTab(this.g, {super.key, this.desktopInlineAction = false});

  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab> {
  String _filter = 'all';

  static const cats = {
    'Alojamiento': (Icons.hotel_rounded, systemIndigo),
    'Comida': (Icons.restaurant_rounded, statusWarn),
    'Transporte': (Icons.local_taxi_rounded, statusInfo),
    'Actividad': (Icons.confirmation_number_rounded, systemPink),
    'Otro': (Icons.receipt_long_rounded, textSecondary),
  };

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final g = widget.g;
    final mine = g.maybeMember(AppStore.me)?.status ?? MStatus.invited;
    final canSubmit = g.settled == null && (mine == MStatus.paid || mine == MStatus.attended);

    final sorted =
        g.expenses.where((e) {
          if (_filter == 'pending') return e.status == EStatus.pending;
          if (_filter == 'paid') return e.status == EStatus.paid;
          return true;
        }).toList()..sort((a, b) {
          int rank(Expense e) =>
              e.status == EStatus.pending && e.payerId != AppStore.me && !e.yes.contains(AppStore.me) && !e.no.contains(AppStore.me)
              ? 0
              : e.status == EStatus.pending
              ? 1
              : 2;
          return rank(a).compareTo(rank(b));
        });

    return Stack(
      children: [
        Scrollbar(
          child: ResponsiveCenter(
            maxWidth: 720,
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 16, 20, widget.desktopInlineAction ? 30 : 100),
              children: [
                if (g.settled == null && mine == MStatus.invited) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(color: statusWarn.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: statusWarn, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            L10n.t(
                              'Aporta tu cuota (${usd(g.quota, 0)} USDC) para activar votos y pedir reembolsos.',
                              'Deposit your share (${usd(g.quota, 0)} USDC) to vote and request refunds.',
                            ),
                            style: const TextStyle(color: textPrimary, fontSize: 12.5),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _depositSheet(context, g),
                          child: Text(L10n.t('Aportar', 'Deposit'), style: const TextStyle(color: yieldMint, fontSize: 12.5)),
                        ),
                      ],
                    ),
                  ),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(L10n.t('Reembolsado del bote', 'Refunded from pot'), style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                              const SizedBox(height: 2),
                              Text(
                                usd(g.spent),
                                style: tabularStyle.copyWith(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(L10n.t('Se aprueba con', 'Approved with'), style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                              const SizedBox(height: 2),
                              Text(
                                L10n.t('${g.needed} de ${g.committed} votos', '${g.needed} of ${g.committed} votes'),
                                style: tabularStyle.copyWith(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (k, lbl) in [('all', L10n.t('Todos', 'All')), ('pending', L10n.t('Pendientes', 'Pending')), ('paid', L10n.t('Reembolsados', 'Refunded'))])
                            ChoiceChip(label: Text(lbl), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
                        ],
                      ),
                    ),
                    if (widget.desktopInlineAction && canSubmit)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                        onPressed: () => _newExpense(context, g),
                        icon: const Icon(Icons.receipt_long_rounded, size: 17),
                        label: Text(L10n.t('Subir recibo', 'Upload receipt'), style: const TextStyle(fontSize: 13)),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (sorted.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: surface1,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderSubtle),
                    ),
                    child: Text(
                      L10n.t(
                        'Aún no hay gastos registrados.\nSube un recibo para pedir reembolso al grupo.',
                        'No expenses yet.\nUpload a receipt to request a refund.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: textSecondary, height: 1.4),
                    ),
                  ),
                for (final e in sorted) _expenseCard(context, s, g, e, canSubmit),
              ],
            ),
          ),
        ),
        if (!widget.desktopInlineAction && g.settled == null)
          Positioned(
            right: 20,
            bottom: 20,
            child: FloatingActionButton.extended(
              heroTag: 'exp',
              backgroundColor: canSubmit ? null : surface3,
              foregroundColor: canSubmit ? null : textMuted,
              onPressed: canSubmit ? () => _newExpense(context, g) : () => snack(context, L10n.t('Primero aporta tu cuota para pedir reembolsos', 'Deposit your share first to request refunds')),
              icon: const Icon(Icons.receipt_long_rounded),
              label: Text(L10n.t('Subir recibo', 'Upload receipt')),
            ),
          ),
      ],
    );
  }

  Widget _expenseCard(BuildContext context, AppStore s, Group g, Expense e, bool canVote) {
    final catMeta = cats[e.category] ?? cats['Otro']!;
    final payer = g.maybeMember(e.payerId);
    final vaultInsufficient = e.status == EStatus.pending && e.yes.length >= g.needed && g.vault < e.amount;
    final quorumFrac = (e.yes.length / g.needed).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: catMeta.$2.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                    child: Icon(catMeta.$1, color: catMeta.$2, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.desc, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(L10n.t('Pagó ${payer?.name ?? 'Integrante'} · ${e.category}', 'Paid by ${payer?.name ?? 'Member'} · ${e.category}'), style: const TextStyle(color: textSecondary, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(usd(e.amount), style: tabularStyle.copyWith(fontSize: 17, fontWeight: FontWeight.w800)),
                      const Text(
                        'USDC',
                        style: TextStyle(color: textMuted, fontSize: 10.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      e.status == EStatus.paid
                          ? L10n.t('Reembolso instantáneo · Gas \$0', 'Instant refund · \$0 gas')
                          : L10n.t(
                              '${e.yes.length} de ${g.needed} aprobaciones${e.no.isNotEmpty ? ' · ${e.no.length} en contra' : ''}',
                              '${e.yes.length} of ${g.needed} approvals${e.no.isNotEmpty ? ' · ${e.no.length} against' : ''}',
                            ),
                      style: tabularStyle.copyWith(color: textSecondary, fontSize: 12),
                    ),
                  ),
                  for (final id in e.yes.take(4))
                    if (g.maybeMember(id) != null) Padding(padding: const EdgeInsets.only(left: 2), child: Avatar(g.maybeMember(id)!.name, size: 20)),
                ],
              ),
              const SizedBox(height: 6),
              if (e.status == EStatus.rejected)
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: const LinearProgressIndicator(minHeight: 5, value: 1, color: statusDanger, backgroundColor: borderSubtle),
                )
              else
                GradientProgress(value: e.status == EStatus.paid ? 1 : quorumFrac),
              if (vaultInsufficient) ...[const SizedBox(height: 8), Pill(L10n.t('Aprobado, pero faltan ${usd(e.amount - g.vault)} en el bote', 'Approved, but pot is short ${usd(e.amount - g.vault)}'), statusWarn)],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      switch (e.status) {
                        EStatus.paid => Pill(L10n.t('Reembolsado', 'Refunded'), yieldMint),
                        EStatus.rejected => Pill(L10n.t('Rechazado', 'Rejected'), statusDanger),
                        EStatus.pending => Pill(L10n.t('En votación', 'Voting'), statusWarn),
                      },
                      if (e.hasReceipt)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.receipt_outlined, size: 14),
                          label: Text(L10n.t('Recibo', 'Receipt'), style: const TextStyle(fontSize: 11.5)),
                          onPressed: () => _showReceiptModal(context, g, e, payer?.name ?? L10n.t('Integrante', 'Member')),
                        ),
                      if (e.explorerUrl != null)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.open_in_new_rounded, size: 14, color: accentPrimary),
                          label: Text(L10n.t('Ver TX', 'View TX'), style: const TextStyle(fontSize: 11.5)),
                          onPressed: () => SolanaWeb.openUrl(e.explorerUrl!),
                        ),
                    ],
                  ),
                  if (!g.live && !(e.status == EStatus.pending && canVote && e.payerId != AppStore.me) && e.status == EStatus.pending && g.settled == null)
                    TextButton(
                      onPressed: () {
                        s.approveExpenseDemo(g, e);
                        if (e.status == EStatus.paid) snack(context, L10n.t('Reembolsados ${usd(e.amount)} USDC (Gas \$0)', 'Refunded ${usd(e.amount)} USDC (\$0 gas)'));
                      },
                      child: Text(L10n.t('Simular aprobación', 'Simulate approval'), style: const TextStyle(color: yieldMint, fontSize: 13)),
                    ),
                ],
              ),
              if (e.status == EStatus.pending && canVote && e.payerId != AppStore.me) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          foregroundColor: e.no.contains(AppStore.me) ? statusDanger : textPrimary,
                          side: BorderSide(color: e.no.contains(AppStore.me) ? statusDanger.withValues(alpha: 0.5) : borderSubtle),
                        ),
                        onPressed: () => s.voteExpense(g, e, false),
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: Text(e.no.contains(AppStore.me) ? L10n.t('Rechazado', 'Rejected') : L10n.t('Rechazar', 'Reject')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          backgroundColor: e.yes.contains(AppStore.me) ? solGreen : textPrimary,
                          foregroundColor: bgCanvas,
                        ),
                        onPressed: () {
                          s.voteExpense(g, e, true);
                          if (!g.live && e.status == EStatus.paid) snack(context, L10n.t('Reembolsados ${usd(e.amount)} USDC a ${payer?.name ?? ''}', 'Refunded ${usd(e.amount)} USDC to ${payer?.name ?? ''}'));
                        },
                        icon: Icon(e.yes.contains(AppStore.me) ? Icons.check_circle_rounded : Icons.check_rounded, size: 18),
                        label: Text(e.yes.contains(AppStore.me) ? L10n.t('Aprobado', 'Approved') : L10n.t('Aprobar', 'Approve')),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showReceiptModal(BuildContext context, Group g, Expense e, String payerName) {
    final catMeta = cats[e.category] ?? cats['Otro']!;
    showAdaptiveModal(
      context,
      maxWidth: 420,
      builder: (c) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ModalHeader(title: L10n.t('Comprobante del gasto', 'Expense receipt'), subtitle: '${g.name} · ${e.category}'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface1,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: catMeta.$2.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                      child: Icon(catMeta.$1, color: catMeta.$2, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.desc, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                          Text(L10n.t('Pagado por $payerName', 'Paid by $payerName'), style: const TextStyle(color: textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    Text(
                      usd(e.amount),
                      style: tabularStyle.copyWith(fontSize: 18, fontWeight: FontWeight.w800, color: yieldMint),
                    ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    Text(L10n.t('Lectura OCR', 'OCR scan'), style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                    const Spacer(),
                    Pill(L10n.t('Verificado (demo)', 'Verified (demo)'), yieldMint),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(L10n.t('Red de reembolso', 'Refund network'), style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                    const Spacer(),
                    Text(L10n.t('Solana USDC · Gas \$0', 'Solana USDC · \$0 gas'), style: tabularStyle.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(L10n.t('Aprobaciones', 'Approvals'), style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                    const Spacer(),
                    Text(L10n.t('${e.yes.length} de ${g.needed} requeridas', '${e.yes.length} of ${g.needed} required'), style: tabularStyle.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _newExpense(BuildContext context, Group g) {
    final s = Store.of(context);
    final d = TextEditingController(), a = TextEditingController();
    var cat = 'Comida';
    var scanState = 0; // 0: idle, 1: scanning, 2: scanned
    var sending = false;
    String? err;

    const ocrSamples = {
      'Alojamiento': ('Seña de hotel', '120.00'),
      'Comida': ('Cena en la playa', '64.50'),
      'Transporte': ('Uber aeropuerto', '28.00'),
      'Actividad': ('Tour en lancha', '45.00'),
      'Otro': ('Hielo y bebidas', '22.00'),
    };

    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ModalHeader(title: L10n.t('Solicitar reembolso', 'Request refund'), subtitle: L10n.t('El grupo aprueba y el bote paga al instante (Gas \$0)', 'Group approves and pot pays instantly (\$0 gas)')),
            const SizedBox(height: 10),
            Pill(L10n.t('Disponible en el bote: ${usd(g.vault)} USDC', 'Available in pot: ${usd(g.vault)} USDC'), yieldMint),
            const SizedBox(height: 12),
            InkWell(
              onTap: scanState == 1
                  ? null
                  : () async {
                      set(() => scanState = 1);
                      await Future.delayed(const Duration(milliseconds: 550));
                      if (!c.mounted) return;
                      final sample = ocrSamples[cat] ?? ocrSamples['Otro']!;
                      set(() {
                        scanState = 2;
                        if (d.text.trim().isEmpty) d.text = sample.$1;
                        if (a.text.trim().isEmpty) a.text = sample.$2;
                        err = null;
                      });
                    },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 78,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: surface1,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scanState == 2 ? yieldMint : borderStrong),
                ),
                child: Center(
                  child: scanState == 1
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: yieldMint)),
                            const SizedBox(width: 10),
                            Text(L10n.t('Leyendo recibo automáticamente…', 'Scanning receipt…'), style: const TextStyle(color: textSecondary, fontSize: 13)),
                          ],
                        )
                      : Text(
                          scanState == 2 ? L10n.t('Recibo leído automáticamente (demo)', 'Receipt scanned (demo)') : L10n.t('Subir o escanear recibo (demo)', 'Upload or scan receipt (demo)'),
                          style: TextStyle(color: scanState == 2 ? yieldMint : textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in cats.keys)
                  ChoiceChip(
                    avatar: Icon(cats[k]!.$1, size: 16, color: cat == k ? Colors.white : textSecondary),
                    label: Text(k),
                    selected: cat == k,
                    onSelected: (_) => set(() => cat = k),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: d,
              decoration: InputDecoration(labelText: L10n.t('Concepto', 'Description'), hintText: L10n.t('Ej. Cena de bienvenida', 'e.g. Welcome dinner')),
              onChanged: (_) => set(() => err = null),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: a,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: L10n.t('Monto', 'Amount'), hintText: '0.00', prefixText: '\$ ', suffixText: 'USDC'),
              onChanged: (_) => set(() => err = null),
            ),
            if (err != null) ...[const SizedBox(height: 8), Text(err!, style: const TextStyle(color: statusDanger, fontSize: 12.5))],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: sending
                    ? null
                    : () async {
                        final amt = double.tryParse(a.text.replaceAll(',', '.')) ?? 0;
                        if (d.text.trim().isEmpty) return set(() => err = L10n.t('Agrega una descripción del gasto', 'Add an expense description'));
                        if (!g.live) {
                          final submitErr = s.addExpense(g, d.text.trim(), amt, cat, hasReceipt: scanState == 2);
                          if (submitErr != null) return set(() => err = submitErr);
                          Navigator.pop(c);
                          snack(context, L10n.t('Gasto enviado. Avisamos al grupo para aprobarlo.', 'Expense sent. Group notified to approve.'));
                          return;
                        }
                        if (amt <= 0) return set(() => err = L10n.t('Ingresa un monto mayor a \$0', 'Enter an amount greater than \$0'));
                        set(() {
                          sending = true;
                          err = null;
                        });
                        final submitErr = await s.addExpenseLive(g, d.text.trim(), amt, cat, hasReceipt: scanState == 2);
                        if (!c.mounted) return;
                        if (submitErr != null) {
                          set(() {
                            sending = false;
                            err = submitErr;
                          });
                        } else {
                          Navigator.pop(c);
                          if (context.mounted) snack(context, L10n.t('Gasto enviado al grupo.', 'Expense sent to group.'));
                        }
                      },
                child: sending
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                    : Text(L10n.t('Enviar al grupo', 'Send to group')),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      d.dispose();
      a.dispose();
    });
  }
}

// ---------------- CIERRE Y LIQUIDACIÓN ----------------

class CloseTab extends StatefulWidget {
  final Group g;
  const CloseTab(this.g, {super.key});

  @override
  State<CloseTab> createState() => _CloseTabState();
}

class _CloseTabState extends State<CloseTab> {
  bool _projectPendingAsFlaked = true;
  bool _settling = false;

  @override
  Widget build(BuildContext context) {
    final s = Store.of(context);
    final g = widget.g;
    final st = g.settled ?? g.computeSettlement(projectPendingAsFlaked: _projectPendingAsFlaked);
    final mine = g.maybeMember(AppStore.me)?.status ?? MStatus.invited;
    final attendedCount = g.by(MStatus.attended).length;
    final canSettle = g.settled == null && g.checkInOpen && attendedCount > 0 && (!g.live || g.isCreator);
    final committedRoster = g.members.where((m) => m.status != MStatus.invited).toList();
    final pendingExpCount = g.pendingExpensesCount;

    return Scrollbar(
      child: ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (g.settled == null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.place_outlined, color: yieldMint, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(L10n.t('1. Confirmar asistencia', '1. Confirm attendance'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3)),
                          ),
                          if (g.checkInOpen) Pill('$attendedCount/${g.committed + g.by(MStatus.flaked).length} check-in', statusInfo),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        L10n.t(
                          'El día del plan cada asistente confirma su llegada. Quien aportó pero no confirma cuenta como cancelación.',
                          'On event day, each attendee confirms arrival. Unconfirmed deposits count as cancelled.',
                        ),
                        style: const TextStyle(color: textSecondary, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      if (!g.checkInOpen)
                        (!g.live || g.isCreator)
                            ? SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => s.openCheckIn(g),
                                  icon: const Icon(Icons.event_available_rounded, size: 18),
                                  label: Text(g.live ? L10n.t('Abrir confirmación de asistencia', 'Open attendance check-in') : L10n.t('Simular que llegó el día', 'Simulate event day')),
                                ),
                              )
                            : Pill(L10n.t('Esperando a que el organizador abra el check-in', 'Waiting for organizer to open check-in'), textSecondary)
                      else ...[
                        if (mine == MStatus.paid)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () async {
                                if (!s.faceIdPay || await biometric(context, L10n.t('Confirmar ubicación y asistencia', 'Confirm location & attendance'))) {
                                  s.checkIn(g, AppStore.me);
                                }
                              },
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
                              label: Text(L10n.t('Confirmar que ya llegué', 'Confirm I arrived')),
                            ),
                          )
                        else
                          Pill(
                            mine == MStatus.attended ? L10n.t('Tu asistencia ya está confirmada', 'Your attendance is confirmed') : L10n.t('Sin aporte activo', 'No active deposit'),
                            mine == MStatus.attended ? yieldMint : textMuted,
                          ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              L10n.t('Lista de asistentes', 'Attendee list'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textSecondary, letterSpacing: -0.05),
                            ),
                            const Spacer(),
                            if (g.by(MStatus.paid).isNotEmpty && (!g.live || g.isCreator))
                              TextButton(
                                onPressed: () => s.checkInAll(g),
                                child: Text(L10n.t('Confirmar todos', 'Check in all'), style: const TextStyle(color: accentPrimary, fontSize: 12)),
                              ),
                          ],
                        ),
                        for (final m in committedRoster)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: surface2,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: borderSubtle),
                              ),
                              child: Row(
                                children: [
                                  Avatar(m.name, size: 30, dim: m.status == MStatus.flaked),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      m.id == AppStore.me ? L10n.t('${m.name} (tú)', '${m.name} (you)') : m.name,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                    ),
                                  ),
                                  if (m.status == MStatus.paid && (!g.live || g.isCreator || m.id == AppStore.me)) ...[
                                    if (!g.live || g.isCreator || m.id == AppStore.me)
                                      TextButton(
                                        onPressed: () => s.checkIn(g, m.id),
                                        child: Text(L10n.t('Llegó', 'Here'), style: const TextStyle(color: yieldMint, fontSize: 12)),
                                      ),
                                    if (!g.live || g.isCreator || m.id == AppStore.me)
                                      TextButton(
                                        onPressed: () {
                                          if (g.live) {
                                            _confirmCancel(context, g, m.id);
                                          } else {
                                            final err = s.cancel(g, m.id);
                                            if (err != null) snack(context, err);
                                          }
                                        },
                                        child: Text(L10n.t('Faltó', 'No-show'), style: const TextStyle(color: statusDanger, fontSize: 12)),
                                      ),
                                  ] else if (m.status == MStatus.paid)
                                    Pill(L10n.t('Pendiente', 'Pending'), statusWarn)
                                  else if (m.status == MStatus.attended)
                                    Pill(L10n.t('Asistió', 'Attended'), statusInfo)
                                  else
                                    Pill(L10n.t('Canceló', 'Cancelled'), statusDanger),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Celebratory header if settled
            if (g.settled != null) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: surface2,
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: [yieldGreen.withValues(alpha: 0.14), surface1],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Pill(L10n.t('Bote liquidado · Acreditado en tu saldo', 'Pot settled · Credited to balance'), yieldMint, icon: Icons.verified_rounded),
                    const SizedBox(height: 10),
                    Text(
                      mine == MStatus.attended
                          ? L10n.t('Recibiste ${usd(st.perAttendee)} USDC', 'You received ${usd(st.perAttendee)} USDC')
                          : mine == MStatus.flaked
                          ? L10n.t('Recuperaste ${usd(st.flakerRefund)} USDC', 'You recovered ${usd(st.flakerRefund)} USDC')
                          : L10n.t('Bote cerrado · ${usd(st.perAttendee)} c/u', 'Pot closed · ${usd(st.perAttendee)} each'),
                      style: tabularStyle.copyWith(fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      L10n.t(
                        'Retirado de ${g.protocol} (+${usd(st.yieldEarned, 4)} rendimiento) · Red Solana · Gas \$0.00',
                        'Withdrawn from ${g.protocol} (+${usd(st.yieldEarned, 4)} yield) · Solana · \$0.00 gas',
                      ),
                      style: const TextStyle(color: textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final txt = L10n.t(
                                'Pernil · ${g.name}\nAsistentes: ${st.attendees} · Cancelaciones: ${st.flakers}\nBote repartido: ${usd(st.pool)} USDC (${usd(st.perAttendee)} c/u)',
                                'Pernil · ${g.name}\nAttendees: ${st.attendees} · Cancelled: ${st.flakers}\nPot distributed: ${usd(st.pool)} USDC (${usd(st.perAttendee)} each)',
                              );
                              Clipboard.setData(ClipboardData(text: txt));
                              snack(context, L10n.t('Resumen de cierre copiado', 'Settlement summary copied'));
                            },
                            icon: const Icon(Icons.share_rounded, size: 17),
                            label: Text(L10n.t('Copiar resumen para el grupo', 'Copy summary for group')),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Waterfall & Unit Math Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g.settled == null ? L10n.t('2. Estimación del reparto por asistente', '2. Estimated payout per attendee') : L10n.t('Resumen del reparto por asistente', 'Payout summary per attendee'),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                          ),
                        ),
                        if (g.settled == null && g.checkInOpen && st.pendingCheckIns > 0)
                          TextButton(
                            onPressed: () => setState(() => _projectPendingAsFlaked = !_projectPendingAsFlaked),
                            child: Text(
                              _projectPendingAsFlaked ? L10n.t('Proyectar: pendientes faltan', 'Project: pending absent') : L10n.t('Proyectar: todos llegan', 'Project: all attend'),
                              style: const TextStyle(fontSize: 11.5, color: statusInfo),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _row(L10n.t('Tu aporte inicial', 'Your initial share'), usd(g.quota)),
                    _row(
                      L10n.t('Subsidio por cancelaciones (${st.flakers})', 'Cancellation bonus (${st.flakers})'),
                      '+${usd(st.subsidyPerAttendee)}',
                      st.subsidyPerAttendee > 0 ? yieldMint : textSecondary,
                    ),
                    _row(L10n.t('Rendimiento generado (${g.protocol})', 'Yield earned (${g.protocol})'), '+${usd(st.yieldPerAttendee, 4)}', yieldMint),
                    _row(
                      L10n.t('Tu parte de gastos del bote', 'Your share of pot expenses'),
                      st.expenseSharePerAttendee > 0 ? '-${usd(st.expenseSharePerAttendee)}' : usd(0),
                      st.expenseSharePerAttendee > 0 ? statusDanger : textSecondary,
                    ),
                    const Divider(height: 20),
                    _row(L10n.t('Bote final (${st.attendees} asistentes)', 'Final pot (${st.attendees} attendees)'), usd(st.pool)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      width: double.infinity,
                      decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(14)),
                      child: Column(
                        children: [
                          Text(L10n.t('Cada asistente recibe', 'Each attendee receives'), style: const TextStyle(color: textSecondary, fontSize: 12.5)),
                          const SizedBox(height: 2),
                          Text(
                            usd(st.perAttendee),
                            style: tabularStyle.copyWith(
                              color: yieldMint,
                              fontFamily: fontDisplay,
                              fontSize: 40,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.2,
                            ),
                          ),
                          Text(
                            '${st.netPerAttendee >= 0 ? L10n.t('+${usd(st.netPerAttendee)} vs. cuota', '+${usd(st.netPerAttendee)} vs. share') : L10n.t('${usd(st.netPerAttendee)} neto', '${usd(st.netPerAttendee)} net')}${st.flakers > 0 ? L10n.t(' · quien canceló recupera ${usd(st.flakerRefund)}', ' · cancelled get ${usd(st.flakerRefund)}') : ''}',
                            style: tabularStyle.copyWith(color: textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Per-Person Ledger Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(L10n.t('Desglose por persona', 'Per-person breakdown'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    for (final entry in st.ledger)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Avatar(entry.member.name, size: 32, dim: entry.member.status == MStatus.invited || entry.member.status == MStatus.flaked),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.member.id == AppStore.me ? L10n.t('${entry.member.name} (tú)', '${entry.member.name} (you)') : entry.member.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                  ),
                                  Text(
                                    entry.deposited == 0
                                        ? L10n.t('No aportó · \$0.00', 'No deposit · \$0.00')
                                        : entry.penaltyPaid > 0
                                        ? L10n.t('Aportó ${usd(entry.deposited, 0)} · Retención −${usd(entry.penaltyPaid)} → Recibe ${usd(entry.finalPayout)}', 'Deposited ${usd(entry.deposited, 0)} · Fee −${usd(entry.penaltyPaid)} → Gets ${usd(entry.finalPayout)}')
                                        : L10n.t('Aportó ${usd(entry.deposited, 0)} → Recibe ${usd(entry.finalPayout)}${entry.reimbursedMidTrip > 0 ? ' (+${usd(entry.reimbursedMidTrip, 0)} reembolsado)' : ''}', 'Deposited ${usd(entry.deposited, 0)} → Gets ${usd(entry.finalPayout)}${entry.reimbursedMidTrip > 0 ? ' (+${usd(entry.reimbursedMidTrip, 0)} refunded)' : ''}'),
                                    style: tabularStyle.copyWith(color: textSecondary, fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              entry.deposited == 0 ? '\$0.00' : '${entry.netDelta >= 0 ? '+' : '−'}${usd(entry.netDelta.abs())}',
                              style: tabularStyle.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: entry.deposited == 0 ? textMuted : (entry.netDelta >= 0 ? yieldMint : statusDanger),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            if (g.settled == null) ...[
              if (!g.checkInOpen || attendedCount == 0 || (g.live && !g.isCreator))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    g.live && !g.isCreator
                        ? L10n.t('Solo quien creó el bote puede cerrarlo y repartir los fondos.', 'Only the pot creator can close and distribute funds.')
                        : !g.checkInOpen
                        ? L10n.t('Habilita la confirmación de asistencia arriba antes de cerrar el bote.', 'Open attendance check-in above before closing the pot.')
                        : L10n.t('Confirma al menos 1 asistente para poder repartir el bote.', 'Confirm at least 1 attendee to distribute the pot.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: statusWarn, fontSize: 12.5),
                  ),
                ),
              FilledButton(
                onPressed: !canSettle || _settling
                    ? null
                    : () async {
                        final closingPreview = g.computeSettlement(projectPendingAsFlaked: true);
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text(L10n.t('¿Cerrar y repartir el bote?', 'Close & distribute pot?')),
                            content: Text(
                              L10n.t(
                                '• ${closingPreview.attendees} asistente(s) reciben ${usd(closingPreview.perAttendee)} ${g.currency} c/u.\n'
                                '${closingPreview.pendingCheckIns > 0 ? '• ${closingPreview.pendingCheckIns} sin confirmar aplican como cancelación.\n' : ''}'
                                '${pendingExpCount > 0 ? '• Tienes $pendingExpCount gasto(s) pendiente(s) que no se reembolsarán.' : '• Se retira todo de ${g.protocol} al instante.'}',
                                '• ${closingPreview.attendees} attendee(s) receive ${usd(closingPreview.perAttendee)} ${g.currency} each.\n'
                                '${closingPreview.pendingCheckIns > 0 ? '• ${closingPreview.pendingCheckIns} unconfirmed count as cancelled.\n' : ''}'
                                '${pendingExpCount > 0 ? '• You have $pendingExpCount pending expense(s) that won\'t be refunded.' : '• All funds withdrawn from ${g.protocol} instantly.'}',
                              ),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L10n.t('Volver', 'Back'))),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L10n.t('Cerrar plan', 'Close pot'))),
                            ],
                          ),
                        );
                        if (ok == true) {
                          if (g.live) {
                            setState(() => _settling = true);
                            final err = await s.settleLive(g);
                            if (!mounted) return;
                            setState(() => _settling = false);
                            if (context.mounted) {
                              if (err != null) {
                                snack(context, err);
                              } else {
                                snack(context, L10n.t('Bote cerrado: reparto enviado desde la bóveda', 'Pot closed: payout sent from vault'));
                              }
                            }
                          } else {
                            final r = s.closeAndSettle(g);
                            if (context.mounted) snack(context, L10n.t('Bote cerrado: ${usd(r.perAttendee)} enviados a cada asistente', 'Pot closed: ${usd(r.perAttendee)} sent to each attendee'));
                          }
                        }
                      },
                child: _settling
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                    : Text(L10n.t('Cerrar plan y repartir', 'Close & distribute')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String a, String b, [Color? c]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(a, style: const TextStyle(color: textSecondary, fontSize: 13)),
        ),
        Text(
          b,
          style: tabularStyle.copyWith(fontWeight: FontWeight.w700, fontSize: 13.5, color: c),
        ),
      ],
    ),
  );
}
