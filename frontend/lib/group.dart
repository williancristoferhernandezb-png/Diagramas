import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend_ui.dart';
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
  return 'https://splityield.app/b/$code';
}

void showInvite(BuildContext context, Group g) {
  final link = _inviteLink(g.code);
  showAdaptiveModal(
    context,
    builder: (c) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ModalHeader(title: 'Invita a ${g.name}', subtitle: 'Comparte el QR o enlace: se unen y aportan en un toque, sin gas'),
        const SizedBox(height: 16),
        FakeQr(link, size: 172),
        const SizedBox(height: 14),
        SelectableText('Código: ${g.code}', style: monoStyle.copyWith(fontSize: 18, letterSpacing: 3, fontWeight: FontWeight.w800)),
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
                    Text('Únete a ${g.name}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text(
                      'Aporte ${usd(g.quota, 0)} ${g.currency} · Rinde ${(g.apy * 100).toStringAsFixed(1)}% anual',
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
                  final text = Uri.encodeComponent('Únete a ${g.name} en SplitYield: $link (código ${g.code})');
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
                  snack(context, 'Enlace de invitación copiado');
                },
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Copiar enlace'),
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
                g.settled != null ? '${g.code} · Liquidado' : '${g.code} · ${formatCountdown(g.date)} · ${g.protocol}',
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
        IconButton(tooltip: 'Invitar amigos', onPressed: () => showInvite(context, g), icon: const Icon(Icons.person_add_alt_rounded)),
      if (g.live)
        IconButton(
          tooltip: 'Actualizar bote',
          onPressed: () {
            s.refreshGroup(g);
            s.refreshGroupVault(g);
          },
          icon: const Icon(Icons.refresh_rounded),
        ),
      if (g.settled == null && (!g.live || g.isCreator))
        PopupMenuButton<String>(
          tooltip: g.live ? 'Opciones de devnet' : 'Simular demo',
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
            const PopupMenuItem(
              value: 'ff',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.fast_forward_rounded),
                title: Text('Simular +30 días de yield'),
              ),
            ),
            if (!g.live) ...[
              const PopupMenuItem(
                value: 'pay',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.groups_rounded),
                  title: Text('Simular aportes de todos'),
                ),
              ),
              const PopupMenuItem(
                value: 'more',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.person_add_rounded),
                  title: Text('Invitar más contactos'),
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
                          _desktopSeg(0, 'Votaciones', pendingVotes),
                          _desktopSeg(1, 'Gastos y reembolsos', pendingExp),
                          _desktopSeg(2, 'Check-in y cierre', checkInAlert),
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
                  const Tab(text: 'Bote'),
                  Tab(child: CountLabel('Votar', pendingVotes)),
                  Tab(child: CountLabel('Gastos', pendingExp)),
                  Tab(child: CountLabel('Cierre', checkInAlert)),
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
    if (avail.isEmpty) return snack(context, 'Ya invitaste a todos tus contactos');
    final sel = <String>{};
    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ModalHeader(title: 'Invitar contactos', subtitle: 'Se unirán al bote para votar y aportar'),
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
                child: Text('Invitar (${sel.length})'),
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
                      Expanded(child: Text(g.settled != null ? 'TOTAL REPARTIDO' : 'TOTAL EN EL BOTE', style: overlineStyle)),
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
                          '~${usd(dailyRate)}/día · Est. cierre +${usd(estEventYield)}',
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
                      _LegendDot(color: textPrimary, label: 'Capital ${usd(g.deposits, 0)}'),
                      _LegendDot(color: yieldMint, label: 'Yield +${usd(g.yieldEarned)}'),
                      _LegendDot(color: statusWarn, label: 'Retenciones +${usd(g.penalties, 0)}'),
                      if (g.spent > 0) _LegendDot(color: statusDanger, label: 'Gastos -${usd(g.spent, 0)}'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GradientProgress(value: g.members.isEmpty ? 0 : g.committed / g.members.length),
                  const SizedBox(height: 8),
                  Text(
                    '${g.committed} de ${g.members.length} cuotas de ${usd(g.quota, 0)} · ${days > 0 ? 'faltan $days días' : formatCountdown(g.date)}',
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
                        label: const Text('Ver vault en Solana Explorer', style: TextStyle(fontSize: 13.5)),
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
                            const Expanded(
                              child: Text(
                                'Escudo anti-cancelación',
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: -0.2),
                              ),
                            ),
                            Pill('${(g.penalty * 100).round()}%', g.penalties > 0 ? yieldMint : statusWarn),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          g.penalty == 0
                              ? 'Este bote no tiene retención por cancelación.'
                              : g.penalties > 0
                              ? 'Ya hay +${usd(g.penalties)} retenidos sumando al bote de los asistentes.'
                              : 'Si alguien cancela, deja ${usd(penaltyAmt)} en el bote y cada asistente recibe ${usd(bonusPerAtt)} extra.',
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
                  title: const Text('Bote liquidado', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    'Se repartieron ${usd(g.settled!.perAttendee)} USDC por asistente · Gas \$0',
                    style: const TextStyle(color: textSecondary, fontSize: 12.5),
                  ),
                ),
              )
            else if (mine == MStatus.invited)
              FilledButton.icon(
                onPressed: () => _depositSheet(context, g),
                icon: const Icon(Icons.bolt_rounded),
                label: Text('Aportar mi cuota · ${usd(g.quota, 0)} USDC'),
              )
            else if (g.settled == null && mine == MStatus.paid)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_rounded, color: yieldMint),
                  title: const Text('Aporte asegurado', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  subtitle: Text(
                    g.penalty > 0 ? 'Si cancelas, ${usd(penaltyAmt)} pasan al bote del grupo' : 'Sin retención por cancelación',
                    style: const TextStyle(color: textSecondary, fontSize: 12.5),
                  ),
                  trailing: TextButton(
                    onPressed: () => _confirmCancel(context, g, AppStore.me),
                    child: const Text('Cancelar', style: TextStyle(color: statusDanger)),
                  ),
                ),
              )
            else if (g.settled == null && mine == MStatus.attended)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.check_circle_rounded, color: statusInfo),
                  title: Text('Asistencia confirmada', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  subtitle: Text(
                    'Tu cuota + rendimientos están listos para el reparto en Cierre.',
                    style: TextStyle(color: textSecondary, fontSize: 12.5),
                  ),
                ),
              ),
            const SizedBox(height: 20),

            // Integrantes Header + Demo quick bar
            Row(
              children: [
                const Text('Integrantes', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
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
                    child: const Text('Todos aportan', style: TextStyle(color: accentPrimary, fontSize: 12)),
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
                                m.id == AppStore.me ? '${m.name} (tú)' : m.name,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                switch (m.status) {
                                  MStatus.invited => 'Pendiente de aportar',
                                  MStatus.paid => 'Aportó · rindiendo',
                                  MStatus.flaked => 'Canceló · su retención va al bote',
                                  MStatus.attended => 'Llegó',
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
                            tooltip: g.live ? 'Marcar ausencia' : 'Simular cancelación',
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
                label: const Text('Simular +30 días de rendimiento'),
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
          const ModalHeader(title: 'Estrategia de rendimiento', subtitle: 'El bote invierte los USDC automáticamente en Solana'),
          const SizedBox(height: 14),
          for (final (name, apy, desc) in [
            ('Lulo', '6.5% anual', 'Agregador de liquidez conservador · liquidez instantánea'),
            ('Kamino', '7.8% anual', 'Bóveda automatizada en USDC · mayor rendimiento'),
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
                '$protocol · ${(apy * 100).toStringAsFixed(1)}% anual',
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
            if (context.mounted) snack(context, 'Aporte confirmado en Solana · ya rinde en ${g.protocol}');
            return;
          }
          if (manual) {
            set(() => checkingPay = false);
            if (context.mounted) snack(context, 'Aún no vemos el pago en la red. Si ya pagaste, espera unos segundos.');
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
              title: 'Aportar ${isUSDC ? '${usd(g.quota, 0)} USDC' : '${solCost.toStringAsFixed(4)} SOL'}',
              subtitle: 'Para ${g.name} · invierte en ${g.protocol}',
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
                          'Si asistes: recuperas tu cuota + ~${usd(estYield)} de rendimiento + retenciones',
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
                          'Si cancelas: ${usd(g.quota * (1 - g.penalty))} vuelven a ti · ${usd(g.quota * g.penalty)} van al grupo',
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
                    'Wallet conectada (${s.walletProvider ?? 'Wallet'})',
                    '${isUSDC ? '${usd(s.usdcBalance)} disp.' : '${s.solBalance.toStringAsFixed(4)} SOL'} · $walletPreview',
                    Icons.account_balance_wallet_rounded,
                  )
                else
                  (
                    0,
                    'Saldo SplitYield',
                    'Disponible ${usd(s.usdcBalance)} · ${s.solBalance.toStringAsFixed(3)} SOL',
                    Icons.account_balance_wallet_outlined,
                  ),
                (1, 'Enlace de cobro (Solana Pay QR)', 'Paga desde Phantom, Solflare u otra app', Icons.qr_code_rounded),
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
                              ? 'Necesitas un poco de SOL para firmar la transacción.'
                              : 'Saldo insuficiente en Devnet para cubrir la cuota.',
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
                          toppingUp ? 'Enviando…' : '+ Faucet ${walletShortGas ? 'SOL' : g.currency}',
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
                      'Escanea para pagar ${payDisplay ?? ''} · verificando automáticamente…',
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
                            snack(context, 'Enlace Solana Pay copiado');
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copiar enlace'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => SolanaWeb.openUrl(payUrl!),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Abrir wallet'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ] else ...[
              for (final (i, title, sub, icon) in [
                (0, 'Saldo SplitYield', 'Disponible ${usd(s.balance)}', Icons.account_balance_wallet_outlined),
                (1, 'Otra wallet (QR)', 'Desde Phantom, Solflare u otra app', Icons.qr_code_rounded),
                (2, 'Tarjeta de débito o crédito', 'Paga directo y deposita en USDC', Icons.credit_card_rounded),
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
                      const Expanded(
                        child: Text('Saldo insuficiente para cubrir la cuota.', style: TextStyle(color: statusWarn, fontSize: 12)),
                      ),
                      TextButton(
                        onPressed: () {
                          s.addFunds(g.quota);
                          set(() {});
                        },
                        child: Text('+ Recargar ${usd(g.quota, 0)}', style: const TextStyle(color: yieldMint, fontSize: 12)),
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
                Text(live ? 'Red: Solana Devnet' : 'Red: Solana', style: const TextStyle(color: textMuted, fontSize: 12)),
                const Spacer(),
                Text(
                  live ? (s.walletConnected ? 'Gas: ~0.000005 SOL' : 'Comisión cubierta por SplitYield') : 'Sin frases semilla · Gas \$0',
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
                  label: Text(checkingPay ? 'Verificando en Solana…' : 'Ya pagué · Verificar'),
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
                        ? 'Procesando en Solana…'
                        : (live
                              ? (s.walletConnected
                                    ? 'Firmar y aportar con ${s.walletProvider ?? "Wallet"}'
                                    : 'Aportar ${isUSDC ? '${usd(g.quota, 0)} USDC' : '${solCost.toStringAsFixed(4)} SOL'}')
                              : (s.faceIdPay ? 'Confirmar ${usd(g.quota, 0)} con biometría' : 'Confirmar aporte · ${usd(g.quota, 0)}')),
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
                              if (context.mounted) snack(context, 'Aporte confirmado en Solana · ya rinde en ${g.protocol}');
                            } else {
                              set(() {
                                sending = false;
                                payErr = err;
                              });
                            }
                            return;
                          }
                          if (s.faceIdPay && !await biometric(c, 'Aportar ${usd(g.quota, 0)} USDC al bote')) return;
                          if (method != 0) s.addFunds(g.quota);
                          s.deposit(g);
                          if (c.mounted) Navigator.pop(c);
                          if (context.mounted) snack(context, 'Aporte confirmado. Ya está rindiendo en ${g.protocol}.');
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
            title: const Row(
              children: [
                Icon(Icons.account_balance_rounded, color: accentPrimary, size: 22),
                SizedBox(width: 8),
                Text('Bóveda del bote', style: TextStyle(fontSize: 17)),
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
                                      ? 'No se pudo consultar la red ahora'
                                      : (ready ? 'Bóveda activa en Solana Devnet' : 'Bóveda lista (se activa en el primer pago)'),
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
                        const Text(
                          'Dirección en Solana',
                          style: TextStyle(color: textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: address));
                            snack(context, 'Dirección copiada');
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
                        const Text(
                          'Balance on-chain del bote',
                          style: TextStyle(color: textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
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
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
              if (address != '...')
                FilledButton.icon(
                  onPressed: () => SolanaWeb.openUrl(explorerUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Ver en Solana Explorer'),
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
                ? '¿Cancelar tu asistencia?'
                : (g.live ? 'Marcar ausencia de ${m.name}' : 'Simular: ${m.name} cancela'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Retención: ${usd(penaltyAmount)} pasan al bote de quienes sí asisten.\n'
                'Devolución: ${usd(refundAmount)} ${self ? 'vuelven a tu saldo' : 'vuelven a ${m.name}'}.',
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
                              ? 'Se devolverán ${refundAmount.toStringAsFixed(2)} USDC desde la bóveda del bote.'
                              : 'Se devolverán ${solRefund.toStringAsFixed(4)} SOL desde la bóveda del bote.',
                          style: const TextStyle(fontSize: 12.5, color: yieldMint),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (processing) ...[
                const SizedBox(height: 12),
                const Row(
                  children: [
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 8),
                    Text('Procesando reembolso en Solana...', style: TextStyle(fontSize: 12.5, color: textSecondary)),
                  ],
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: processing ? null : () => Navigator.pop(c), child: const Text('Volver')),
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
                            snack(context, 'Cancelación confirmada · Reembolso de $amountLabel enviado');
                          }
                        }
                      } else {
                        final err = s.cancel(g, uid);
                        Navigator.pop(c);
                        if (err != null && context.mounted) snack(context, err);
                      }
                    },
              child: Text(processing ? 'Procesando...' : 'Cancelar asistencia'),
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
                        const Expanded(
                          child: Text(
                            'Votaciones rápidas (Pollar)',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                          onPressed: () => _newPoll(context, g),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Nueva votación', style: TextStyle(fontSize: 13)),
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
                        const Text(
                          'Aún no hay votaciones en este bote.\nDecidan destino, fecha o restaurante en 1 toque.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: textSecondary),
                        ),
                        if (g.settled == null) ...[
                          const SizedBox(height: 14),
                          FilledButton(onPressed: () => _newPoll(context, g), child: const Text('Crear primera votación')),
                        ],
                      ],
                    ),
                  )
                else ...[
                  if (openPolls.isNotEmpty) ...[_groupHeader('Abiertas', openPolls.length), for (final p in openPolls) _pollCard(context, s, p)],
                  if (closedPolls.isNotEmpty) ...[
                    _groupHeader('Cerradas', closedPolls.length),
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
              label: const Text('Nueva votación'),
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
                    Pill(p.isTie ? 'Empate' : 'Cerrada', p.isTie ? statusWarn : textSecondary)
                  else if (myVoteMissing)
                    const Pill('Tu voto falta', statusWarn)
                  else
                    const Pill('Abierta', yieldMint),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (author != null) ...[Avatar(author.name, size: 18), const SizedBox(width: 6)],
                  Expanded(
                    child: Text(
                      '${author != null ? '${author.name} · ' : ''}$votedMembers/${g.members.length} votaron',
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
                  Text('${p.total} ${p.total == 1 ? 'voto' : 'votos'}', style: tabularStyle.copyWith(color: textMuted, fontSize: 12)),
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
                                  title: const Text('¿Cerrar votación?'),
                                  content: Text(
                                    p.total == 0
                                        ? 'Nadie ha votado todavía.'
                                        : p.isTie
                                        ? 'Actualmente hay un empate entre ${p.winners.map((w) => w.text).join(' y ')}.'
                                        : 'Aún faltan ${g.members.length - votedMembers} por votar.',
                                  ),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Seguir abierta')),
                                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cerrar ahora')),
                                  ],
                                ),
                              );
                              if (ok != true) return;
                            }
                            HapticFeedback.mediumImpact();
                            s.closePoll(g, p);
                          },
                          child: const Text('Cerrar votación'),
                        ),
                      ),
                    ),
                  if (p.closed && p.total > 0)
                    Expanded(
                      child: Text(
                        p.isTie ? 'Empate: ${p.winners.map((w) => w.text).join(' · ')}' : 'Ganó ${p.winner.text}',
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

    const presets = {
      '¿Dónde cenamos?': ['Tacos', 'Sushi', 'Pizza'],
      '¿Qué día salimos?': ['Viernes', 'Sábado', 'Domingo'],
      '¿Cómo vamos?': ['Uber compartido', 'Auto propio', 'Transporte público'],
    };

    showAdaptiveModal(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ModalHeader(title: 'Nueva votación', subtitle: 'El grupo decide rápido en un toque'),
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
              decoration: const InputDecoration(labelText: 'Pregunta', hintText: 'Ej. ¿Qué actividad reservamos?'),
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
                        decoration: InputDecoration(hintText: 'Opción ${i + 1}'),
                        onChanged: (_) => set(() => err = null),
                      ),
                    ),
                    if (opts.length > 2)
                      IconButton(
                        tooltip: 'Quitar opción',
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
                label: const Text('Agregar opción'),
              ),
            if (err != null) ...[const SizedBox(height: 6), Text(err!, style: const TextStyle(color: statusDanger, fontSize: 12.5))],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final o = opts.map((e) => e.text.trim()).where((e) => e.isNotEmpty).toSet().toList();
                  if (q.text.trim().isEmpty || o.length < 2) {
                    return set(() => err = 'Escribe una pregunta y al menos 2 opciones distintas');
                  }
                  s.createPoll(g, q.text.trim(), o);
                  Navigator.pop(c);
                },
                child: const Text('Publicar votación'),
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
                            'Aporta tu cuota (${usd(g.quota, 0)} USDC) para activar votos y pedir reembolsos.',
                            style: const TextStyle(color: textPrimary, fontSize: 12.5),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _depositSheet(context, g),
                          child: const Text('Aportar', style: TextStyle(color: yieldMint, fontSize: 12.5)),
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
                              const Text('Reembolsado del bote', style: TextStyle(color: textSecondary, fontSize: 12.5)),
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
                              const Text('Se aprueba con', style: TextStyle(color: textSecondary, fontSize: 12.5)),
                              const SizedBox(height: 2),
                              Text(
                                '${g.needed} de ${g.committed} votos',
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
                          for (final (k, lbl) in [('all', 'Todos'), ('pending', 'Pendientes'), ('paid', 'Reembolsados')])
                            ChoiceChip(label: Text(lbl), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
                        ],
                      ),
                    ),
                    if (widget.desktopInlineAction && canSubmit)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                        onPressed: () => _newExpense(context, g),
                        icon: const Icon(Icons.receipt_long_rounded, size: 17),
                        label: const Text('Subir recibo', style: TextStyle(fontSize: 13)),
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
                    child: const Text(
                      'Aún no hay gastos registrados.\nSube un recibo para pedir reembolso al grupo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: textSecondary, height: 1.4),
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
              onPressed: canSubmit ? () => _newExpense(context, g) : () => snack(context, 'Primero aporta tu cuota para pedir reembolsos'),
              icon: const Icon(Icons.receipt_long_rounded),
              label: const Text('Subir recibo'),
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
                        Text('Pagó ${payer?.name ?? 'Integrante'} · ${e.category}', style: const TextStyle(color: textSecondary, fontSize: 12)),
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
                          ? 'Reembolso instantáneo · Gas \$0'
                          : '${e.yes.length} de ${g.needed} aprobaciones${e.no.isNotEmpty ? ' · ${e.no.length} en contra' : ''}',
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
              if (vaultInsufficient) ...[const SizedBox(height: 8), Pill('Aprobado, pero faltan ${usd(e.amount - g.vault)} en el bote', statusWarn)],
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
                        EStatus.paid => const Pill('Reembolsado', yieldMint),
                        EStatus.rejected => const Pill('Rechazado', statusDanger),
                        EStatus.pending => const Pill('En votación', statusWarn),
                      },
                      if (e.hasReceipt)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.receipt_outlined, size: 14),
                          label: const Text('Recibo', style: TextStyle(fontSize: 11.5)),
                          onPressed: () => _showReceiptModal(context, g, e, payer?.name ?? 'Integrante'),
                        ),
                      if (e.explorerUrl != null)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.open_in_new_rounded, size: 14, color: accentPrimary),
                          label: const Text('Ver TX', style: TextStyle(fontSize: 11.5)),
                          onPressed: () => SolanaWeb.openUrl(e.explorerUrl!),
                        ),
                    ],
                  ),
                  if (!g.live && !(e.status == EStatus.pending && canVote && e.payerId != AppStore.me) && e.status == EStatus.pending && g.settled == null)
                    TextButton(
                      onPressed: () {
                        s.approveExpenseDemo(g, e);
                        if (e.status == EStatus.paid) snack(context, 'Reembolsados ${usd(e.amount)} USDC (Gas \$0)');
                      },
                      child: const Text('Simular aprobación', style: TextStyle(color: yieldMint, fontSize: 13)),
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
                        label: Text(e.no.contains(AppStore.me) ? 'Rechazado' : 'Rechazar'),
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
                          if (!g.live && e.status == EStatus.paid) snack(context, 'Reembolsados ${usd(e.amount)} USDC a ${payer?.name ?? ''}');
                        },
                        icon: Icon(e.yes.contains(AppStore.me) ? Icons.check_circle_rounded : Icons.check_rounded, size: 18),
                        label: Text(e.yes.contains(AppStore.me) ? 'Aprobado' : 'Aprobar'),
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
          ModalHeader(title: 'Comprobante del gasto', subtitle: '${g.name} · ${e.category}'),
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
                          Text('Pagado por $payerName', style: const TextStyle(color: textSecondary, fontSize: 12)),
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
                    const Text('Lectura OCR', style: TextStyle(color: textSecondary, fontSize: 12.5)),
                    const Spacer(),
                    const Pill('Verificado (demo)', yieldMint),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Red de reembolso', style: TextStyle(color: textSecondary, fontSize: 12.5)),
                    const Spacer(),
                    Text('Solana USDC · Gas \$0', style: tabularStyle.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Aprobaciones', style: TextStyle(color: textSecondary, fontSize: 12.5)),
                    const Spacer(),
                    Text('${e.yes.length} de ${g.needed} requeridas', style: tabularStyle.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600)),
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
            ModalHeader(title: 'Solicitar reembolso', subtitle: 'El grupo aprueba y el bote paga al instante (Gas \$0)'),
            const SizedBox(height: 10),
            Pill('Disponible en el bote: ${usd(g.vault)} USDC', yieldMint),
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
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: yieldMint)),
                            SizedBox(width: 10),
                            Text('Leyendo recibo automáticamente…', style: TextStyle(color: textSecondary, fontSize: 13)),
                          ],
                        )
                      : Text(
                          scanState == 2 ? 'Recibo leído automáticamente (demo)' : 'Subir o escanear recibo (demo)',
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
              decoration: const InputDecoration(labelText: 'Concepto', hintText: 'Ej. Cena de bienvenida'),
              onChanged: (_) => set(() => err = null),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: a,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Monto', hintText: '0.00', prefixText: '\$ ', suffixText: 'USDC'),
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
                        if (d.text.trim().isEmpty) return set(() => err = 'Agrega una descripción del gasto');
                        if (!g.live) {
                          final submitErr = s.addExpense(g, d.text.trim(), amt, cat, hasReceipt: scanState == 2);
                          if (submitErr != null) return set(() => err = submitErr);
                          Navigator.pop(c);
                          snack(context, 'Gasto enviado. Avisamos al grupo para aprobarlo.');
                          return;
                        }
                        if (amt <= 0) return set(() => err = 'Ingresa un monto mayor a \$0');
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
                          if (context.mounted) snack(context, 'Gasto enviado al grupo.');
                        }
                      },
                child: sending
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                    : const Text('Enviar al grupo'),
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
                          const Expanded(
                            child: Text('1. Confirmar asistencia', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3)),
                          ),
                          if (g.checkInOpen) Pill('$attendedCount/${g.committed + g.by(MStatus.flaked).length} check-in', statusInfo),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'El día del plan cada asistente confirma su llegada. Quien aportó pero no confirma cuenta como cancelación.',
                        style: TextStyle(color: textSecondary, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      if (!g.checkInOpen)
                        (!g.live || g.isCreator)
                            ? SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => s.openCheckIn(g),
                                  icon: const Icon(Icons.event_available_rounded, size: 18),
                                  label: Text(g.live ? 'Abrir confirmación de asistencia' : 'Simular que llegó el día'),
                                ),
                              )
                            : const Pill('Esperando a que el organizador abra el check-in', textSecondary)
                      else ...[
                        if (mine == MStatus.paid)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () async {
                                if (!s.faceIdPay || await biometric(context, 'Confirmar ubicación y asistencia')) {
                                  s.checkIn(g, AppStore.me);
                                }
                              },
                              icon: const Icon(Icons.check_circle_outline_rounded, size: 19),
                              label: const Text('Confirmar que ya llegué'),
                            ),
                          )
                        else
                          Pill(
                            mine == MStatus.attended ? 'Tu asistencia ya está confirmada' : 'Sin aporte activo',
                            mine == MStatus.attended ? yieldMint : textMuted,
                          ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Text(
                              'Lista de asistentes',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textSecondary, letterSpacing: -0.05),
                            ),
                            const Spacer(),
                            if (g.by(MStatus.paid).isNotEmpty && (!g.live || g.isCreator))
                              TextButton(
                                onPressed: () => s.checkInAll(g),
                                child: const Text('Confirmar todos', style: TextStyle(color: accentPrimary, fontSize: 12)),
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
                                      m.id == AppStore.me ? '${m.name} (tú)' : m.name,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                    ),
                                  ),
                                  if (m.status == MStatus.paid && (!g.live || g.isCreator || m.id == AppStore.me)) ...[
                                    if (!g.live || g.isCreator || m.id == AppStore.me)
                                      TextButton(
                                        onPressed: () => s.checkIn(g, m.id),
                                        child: const Text('Llegó', style: TextStyle(color: yieldMint, fontSize: 12)),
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
                                        child: const Text('Faltó', style: TextStyle(color: statusDanger, fontSize: 12)),
                                      ),
                                  ] else if (m.status == MStatus.paid)
                                    const Pill('Pendiente', statusWarn)
                                  else if (m.status == MStatus.attended)
                                    const Pill('Asistió', statusInfo)
                                  else
                                    const Pill('Canceló', statusDanger),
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
                    const Pill('Bote liquidado · Acreditado en tu saldo', yieldMint, icon: Icons.verified_rounded),
                    const SizedBox(height: 10),
                    Text(
                      mine == MStatus.attended
                          ? 'Recibiste ${usd(st.perAttendee)} USDC'
                          : mine == MStatus.flaked
                          ? 'Recuperaste ${usd(st.flakerRefund)} USDC'
                          : 'Bote cerrado · ${usd(st.perAttendee)} c/u',
                      style: tabularStyle.copyWith(fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Retirado de ${g.protocol} (+${usd(st.yieldEarned, 4)} rendimiento) · Red Solana · Gas \$0.00',
                      style: const TextStyle(color: textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final txt =
                                  'SplitYield · ${g.name}\nAsistentes: ${st.attendees} · Cancelaciones: ${st.flakers}\nBote repartido: ${usd(st.pool)} USDC (${usd(st.perAttendee)} c/u)';
                              Clipboard.setData(ClipboardData(text: txt));
                              snack(context, 'Resumen de cierre copiado');
                            },
                            icon: const Icon(Icons.share_rounded, size: 17),
                            label: const Text('Copiar resumen para el grupo'),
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
                            g.settled == null ? '2. Estimación del reparto por asistente' : 'Resumen del reparto por asistente',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                          ),
                        ),
                        if (g.settled == null && g.checkInOpen && st.pendingCheckIns > 0)
                          TextButton(
                            onPressed: () => setState(() => _projectPendingAsFlaked = !_projectPendingAsFlaked),
                            child: Text(
                              _projectPendingAsFlaked ? 'Proyectar: pendientes faltan' : 'Proyectar: todos llegan',
                              style: const TextStyle(fontSize: 11.5, color: statusInfo),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _row('Tu aporte inicial', usd(g.quota)),
                    _row(
                      'Subsidio por cancelaciones (${st.flakers})',
                      '+${usd(st.subsidyPerAttendee)}',
                      st.subsidyPerAttendee > 0 ? yieldMint : textSecondary,
                    ),
                    _row('Rendimiento generado (${g.protocol})', '+${usd(st.yieldPerAttendee, 4)}', yieldMint),
                    _row(
                      'Tu parte de gastos del bote',
                      st.expenseSharePerAttendee > 0 ? '-${usd(st.expenseSharePerAttendee)}' : usd(0),
                      st.expenseSharePerAttendee > 0 ? statusDanger : textSecondary,
                    ),
                    const Divider(height: 20),
                    _row('Bote final (${st.attendees} asistentes)', usd(st.pool)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      width: double.infinity,
                      decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(14)),
                      child: Column(
                        children: [
                          const Text('Cada asistente recibe', style: TextStyle(color: textSecondary, fontSize: 12.5)),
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
                            '${st.netPerAttendee >= 0 ? '+${usd(st.netPerAttendee)} vs. cuota' : '${usd(st.netPerAttendee)} neto'}${st.flakers > 0 ? ' · quien canceló recupera ${usd(st.flakerRefund)}' : ''}',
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
                    const Text('Desglose por persona', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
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
                                    entry.member.id == AppStore.me ? '${entry.member.name} (tú)' : entry.member.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                                  ),
                                  Text(
                                    entry.deposited == 0
                                        ? 'No aportó · \$0.00'
                                        : entry.penaltyPaid > 0
                                        ? 'Aportó ${usd(entry.deposited, 0)} · Retención −${usd(entry.penaltyPaid)} → Recibe ${usd(entry.finalPayout)}'
                                        : 'Aportó ${usd(entry.deposited, 0)} → Recibe ${usd(entry.finalPayout)}${entry.reimbursedMidTrip > 0 ? ' (+${usd(entry.reimbursedMidTrip, 0)} reembolsado)' : ''}',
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
                        ? 'Solo quien creó el bote puede cerrarlo y repartir los fondos.'
                        : !g.checkInOpen
                        ? 'Habilita la confirmación de asistencia arriba antes de cerrar el bote.'
                        : 'Confirma al menos 1 asistente para poder repartir el bote.',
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
                            title: const Text('¿Cerrar y repartir el bote?'),
                            content: Text(
                              '• ${closingPreview.attendees} asistente(s) reciben ${usd(closingPreview.perAttendee)} ${g.currency} c/u.\n'
                              '${closingPreview.pendingCheckIns > 0 ? '• ${closingPreview.pendingCheckIns} sin confirmar aplican como cancelación.\n' : ''}'
                              '${pendingExpCount > 0 ? '• Tienes $pendingExpCount gasto(s) pendiente(s) que no se reembolsarán.' : '• Se retira todo de ${g.protocol} al instante.'}',
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Volver')),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cerrar plan')),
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
                                snack(context, 'Bote cerrado: reparto enviado desde la bóveda');
                              }
                            }
                          } else {
                            final r = s.closeAndSettle(g);
                            if (context.mounted) snack(context, 'Bote cerrado: ${usd(r.perAttendee)} enviados a cada asistente');
                          }
                        }
                      },
                child: _settling
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: bgCanvas))
                    : const Text('Cerrar plan y repartir'),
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
