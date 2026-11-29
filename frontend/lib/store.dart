import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'l10n.dart';
import 'solana_web.dart';

// Dos modos:
// - Demo: todo vive en memoria del dispositivo (sin servidor ni dinero real).
// - Conectado: hay sesión con el backend, que es la fuente de verdad de botes, cobros y pagos.
//   Se guarda una copia local para mostrar datos aunque el servidor esté dormido o sin red.

enum MStatus { invited, paid, flaked, attended }

enum ActivityType { deposit, yield, vote, expense, penalty, settlement, info }

/// `unknown`: todavía no se consultó el backend (p. ej. en tests que montan la app sin `main`).
enum BackendStatus { unknown, checking, online, offline }

class Member {
  final String id, name;
  MStatus status;
  Member(this.id, this.name, [this.status = MStatus.invited]);
}

MStatus _statusFrom(String? s) => switch (s) {
  'paid' => MStatus.paid,
  'flaked' => MStatus.flaked,
  'attended' => MStatus.attended,
  _ => MStatus.invited,
};

EStatus _expenseStatusFrom(String? s) => switch (s) {
  'paid' => EStatus.paid,
  'rejected' => EStatus.rejected,
  _ => EStatus.pending,
};

ActivityType activityTypeFrom(String? s) => switch (s) {
  'deposit' => ActivityType.deposit,
  'yield' => ActivityType.yield,
  'vote' => ActivityType.vote,
  'expense' => ActivityType.expense,
  'penalty' => ActivityType.penalty,
  'settlement' => ActivityType.settlement,
  _ => ActivityType.info,
};

IconData activityIcon(ActivityType t) => switch (t) {
  ActivityType.deposit => Icons.savings_rounded,
  ActivityType.yield => Icons.trending_up_rounded,
  ActivityType.vote => Icons.how_to_vote_rounded,
  ActivityType.expense => Icons.receipt_long_rounded,
  ActivityType.penalty => Icons.shield_rounded,
  ActivityType.settlement => Icons.celebration_rounded,
  ActivityType.info => Icons.info_outline_rounded,
};

DateTime _date(Object? v) => DateTime.tryParse(v?.toString() ?? '')?.toLocal() ?? DateTime.now();
double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

class PollOption {
  final String text;
  final Set<String> voters = {};
  PollOption(this.text);
}

class Poll {
  final String id, question, authorId;
  final List<PollOption> options;
  final DateTime createdAt;
  bool closed = false;
  Poll(this.id, this.question, List<String> opts, {this.authorId = AppStore.me, DateTime? createdAt})
    : options = opts.map(PollOption.new).toList(),
      createdAt = createdAt ?? DateTime.now();

  int get total => options.fold(0, (a, o) => a + o.voters.length);
  int get maxVotes => options.fold(0, (m, o) => max(m, o.voters.length));
  List<PollOption> get winners => maxVotes == 0 ? const [] : options.where((o) => o.voters.length == maxVotes).toList();
  bool get isTie => winners.length > 1;
  PollOption get winner => options.isEmpty ? PollOption('') : options.reduce((a, b) => b.voters.length > a.voters.length ? b : a);
  String? voteOf(String uid) => options.where((o) => o.voters.contains(uid)).map((o) => o.text).firstOrNull;
}

enum EStatus { pending, paid, rejected }

class Expense {
  final String id, payerId, desc, category;
  final double amount;
  final bool hasReceipt;
  final Set<String> yes = {}, no = {};
  EStatus status = EStatus.pending;
  String? txSignature;
  String? get explorerUrl => txSignature == null ? null : 'https://explorer.solana.com/tx/$txSignature?cluster=devnet';
  DateTime at;
  Expense(this.id, this.payerId, this.desc, this.amount, this.category, {this.hasReceipt = true, DateTime? at}) : at = at ?? DateTime.now();
}

class Activity {
  final String groupId, group, text;
  final IconData icon;
  final ActivityType type;
  final String? txSignature;
  String? get explorerUrl => txSignature == null ? null : 'https://explorer.solana.com/tx/$txSignature?cluster=devnet';
  final DateTime at;
  Activity(this.group, this.text, this.icon, {this.groupId = '', this.type = ActivityType.info, this.txSignature, DateTime? at}) : at = at ?? DateTime.now();

  factory Activity.fromServer(Map<String, dynamic> j) {
    final type = activityTypeFrom(j['type'] as String?);
    return Activity(
      (j['groupName'] as String?) ?? 'Tu cuenta',
      (j['text'] as String?) ?? '',
      activityIcon(type),
      groupId: (j['groupCode'] as String?) ?? '',
      type: type,
      txSignature: j['txSignature'] as String?,
      at: _date(j['at']),
    );
  }
}

class MemberSettlement {
  final Member member;
  final double deposited, reimbursedMidTrip, penaltyPaid, subsidyReceived, yieldReceived, finalPayout, netDelta;
  const MemberSettlement({
    required this.member,
    required this.deposited,
    required this.reimbursedMidTrip,
    required this.penaltyPaid,
    required this.subsidyReceived,
    required this.yieldReceived,
    required this.finalPayout,
    required this.netDelta,
  });
}

class Settlement {
  final double deposits, penalties, yieldEarned, spent, pool, perAttendee, flakerRefund;
  final double subsidyPerAttendee, yieldPerAttendee, expenseSharePerAttendee, netPerAttendee, normalNetWithoutFlakers;
  final int attendees, flakers, pendingCheckIns;
  final List<MemberSettlement> ledger;
  final String? txSignature;
  String? get explorerUrl => txSignature == null ? null : 'https://explorer.solana.com/tx/$txSignature?cluster=devnet';
  Settlement({
    required this.deposits,
    required this.penalties,
    required this.yieldEarned,
    required this.spent,
    required this.pool,
    required this.perAttendee,
    required this.flakerRefund,
    required this.attendees,
    required this.flakers,
    this.pendingCheckIns = 0,
    this.subsidyPerAttendee = 0,
    this.yieldPerAttendee = 0,
    this.expenseSharePerAttendee = 0,
    this.netPerAttendee = 0,
    this.normalNetWithoutFlakers = 0,
    this.ledger = const [],
    this.txSignature,
  });
}

class Group {
  final String id, code;
  String name, kind; // kind: clave de groupKinds (viaje, cena, cumple…)
  double quota, penalty, apy; // penalty 0..1, apy 0..1
  String protocol;
  String currency; // 'SOL' o 'USDC' — moneda del depósito on-chain
  DateTime date;
  final List<Member> members;
  final List<Poll> polls = [];
  final List<Expense> expenses = [];
  double yieldEarned = 0;
  bool checkInOpen = false;
  Settlement? settled;

  // ── Modo conectado (datos del servidor) ──
  bool live = false;
  String creatorId = AppStore.me;
  String? bovedaPublicKey; // dirección Solana de la bóveda del bote
  double baseYield = 0, yieldPerSecond = 0; // rendimiento del servidor, interpolado en vivo
  DateTime? yieldAt;
  double? onchainVault; // saldo real de la bóveda leído de la cadena
  bool vaultLoading = false;
  String? vaultError;
  bool get isCreator => creatorId == AppStore.me;

  Group({
    required this.id,
    required this.code,
    required this.name,
    required this.kind,
    required this.quota,
    required this.penalty,
    required this.apy,
    required this.protocol,
    required this.date,
    required this.members,
    this.currency = 'USDC',
  });

  factory Group.fromServer(Map<String, dynamic> j, String myId) {
    final g = Group(
      id: j['code'] as String,
      code: j['code'] as String,
      name: '',
      kind: 'viaje',
      quota: 0,
      penalty: 0,
      apy: 0,
      protocol: 'Lulo',
      date: DateTime.now(),
      members: [],
    );
    g.applyServer(j, myId);
    return g;
  }

  /// Copia el estado del servidor sobre este objeto (la UI mantiene la misma referencia).
  /// El id del usuario actual se traduce a [AppStore.me] para reutilizar toda la lógica de la UI.
  void applyServer(Map<String, dynamic> j, String myId) {
    String uid(Object? id) => id == myId ? AppStore.me : (id?.toString() ?? '');
    live = true;
    name = j['name'] as String? ?? name;
    kind = j['kind'] as String? ?? kind;
    quota = _num(j['quota']);
    penalty = _num(j['penalty']);
    apy = _num(j['apy']);
    protocol = j['protocol'] as String? ?? protocol;
    currency = j['currency'] as String? ?? currency;
    date = _date(j['date']);
    creatorId = uid(j['creatorId']);
    bovedaPublicKey = (j['vault'] as Map?)?['address'] as String?;
    checkInOpen = j['checkInOpen'] == true;
    members
      ..clear()
      ..addAll([
        for (final m in (j['members'] as List? ?? const []).cast<Map<String, dynamic>>())
          Member(uid(m['userId']), (m['name'] as String?)?.isNotEmpty == true ? m['name'] as String : 'Integrante', _statusFrom(m['status'] as String?)),
      ]);
    polls
      ..clear()
      ..addAll([
        for (final pj in (j['polls'] as List? ?? const []).cast<Map<String, dynamic>>())
          () {
            final opts = (pj['options'] as List? ?? const []).cast<Map<String, dynamic>>();
            final p = Poll(pj['id'] as String, pj['question'] as String? ?? '', [for (final o in opts) o['text'] as String? ?? ''],
                authorId: uid(pj['authorId']), createdAt: _date(pj['createdAt']));
            for (var i = 0; i < opts.length; i++) {
              p.options[i].voters.addAll([for (final v in (opts[i]['voters'] as List? ?? const [])) uid(v)]);
            }
            p.closed = pj['closed'] == true;
            return p;
          }(),
      ]);
    expenses
      ..clear()
      ..addAll([
        for (final ej in (j['expenses'] as List? ?? const []).cast<Map<String, dynamic>>())
          Expense(ej['id'] as String, uid(ej['payerId']), ej['desc'] as String? ?? '', _num(ej['amount']), ej['category'] as String? ?? 'Otro',
              hasReceipt: ej['hasReceipt'] != false, at: _date(ej['at']))
            ..yes.addAll([for (final v in (ej['yes'] as List? ?? const [])) uid(v)])
            ..no.addAll([for (final v in (ej['no'] as List? ?? const [])) uid(v)])
            ..status = _expenseStatusFrom(ej['status'] as String?)
            ..txSignature = ej['txSignature'] as String?,
      ]);
    final settledJson = j['settled'] as Map<String, dynamic>?;
    if (settledJson != null) {
      baseYield = yieldEarned = _num(settledJson['yieldEarned']);
      yieldPerSecond = 0;
      settled = null;
      settled = computeSettlement(projectPendingAsFlaked: true);
    } else {
      settled = null;
      baseYield = _num(j['yieldEarned']);
      yieldAt = _date(j['yieldAt']);
      yieldPerSecond = _num(j['yieldPerSecond']);
      tickYield();
    }
  }

  /// Rendimiento en tiempo real a partir del último valor del servidor.
  void tickYield() {
    if (!live || settled != null) return;
    final since = yieldAt == null ? 0.0 : DateTime.now().difference(yieldAt!).inMilliseconds / 1000;
    yieldEarned = baseYield + yieldPerSecond * max(0.0, since);
  }

  Iterable<Member> by(MStatus s) => members.where((m) => m.status == s);
  int get committed => by(MStatus.paid).length + by(MStatus.attended).length;
  int get activeRosterCount => members.where((m) => m.status != MStatus.flaked).length;
  double get deposits => committed * quota;
  double get penalties => by(MStatus.flaked).length * quota * penalty;
  double get spent => expenses.where((e) => e.status == EStatus.paid).fold(0.0, (a, e) => a + e.amount);
  double get vault => max(0.0, deposits + penalties + yieldEarned - spent);
  double get grossInflows => deposits + penalties + yieldEarned;
  int get needed => max(1, committed ~/ 2 + 1); // mayoría simple de quienes aportaron

  Member? maybeMember(String id) => members.where((m) => m.id == id).firstOrNull;
  Member member(String id) => members.firstWhere((m) => m.id == id);
  bool isMember(String uid) => members.any((m) => m.id == uid);

  int get pendingExpensesCount => expenses.where((e) => e.status == EStatus.pending).length;

  int pendingVotesFor(String uid) => settled != null ? 0 : polls.where((p) => !p.closed && p.voteOf(uid) == null).length;
  int pendingApprovalsFor(String uid) {
    final m = maybeMember(uid);
    if (m == null || (m.status != MStatus.paid && m.status != MStatus.attended) || settled != null) return 0;
    return expenses.where((e) => e.status == EStatus.pending && e.payerId != uid && !e.yes.contains(uid) && !e.no.contains(uid)).length;
  }

  double dailyYieldRate() => vault * apy / 365;
  double projectedYieldToEvent() {
    final d = max(0, daysUntil(date));
    return dailyYieldRate() * d;
  }

  /// Reparto final: asistentes se llevan el bote; quien canceló recupera su garantía menos la retención.
  Settlement computeSettlement({bool projectPendingAsFlaked = false, String? txSignature}) {
    final pendingCheckIns = by(MStatus.paid).length;
    final attendedCount = by(MStatus.attended).length;
    final alreadyFlakedCount = by(MStatus.flaked).length;

    final effectiveTreatPaidAsFlaked = settled != null || (checkInOpen && projectPendingAsFlaked);
    final effectiveAttendees = effectiveTreatPaidAsFlaked ? attendedCount : (attendedCount + pendingCheckIns);
    final effectiveFlakers = effectiveTreatPaidAsFlaked ? (alreadyFlakedCount + pendingCheckIns) : alreadyFlakedCount;

    final effectiveDeposits = effectiveAttendees * quota;
    final effectivePenalties = effectiveFlakers * quota * penalty;
    final pool = max(0.0, effectiveDeposits + effectivePenalties + yieldEarned - spent);
    final perAtt = effectiveAttendees == 0 ? 0.0 : pool / effectiveAttendees;
    final flakerRef = quota * (1 - penalty);

    final subPerAtt = effectiveAttendees == 0 ? 0.0 : effectivePenalties / effectiveAttendees;
    final yldPerAtt = effectiveAttendees == 0 ? 0.0 : yieldEarned / effectiveAttendees;
    final expPerAtt = effectiveAttendees == 0 ? 0.0 : spent / effectiveAttendees;
    final netPerAtt = effectiveAttendees == 0 ? 0.0 : perAtt - quota;

    final totalParticipants = effectiveAttendees + effectiveFlakers;
    final normalNet = totalParticipants == 0 ? 0.0 : ((yieldEarned - spent) / totalParticipants);

    final ledger = <MemberSettlement>[];
    for (final m in members) {
      final reimbursed = expenses.where((e) => e.status == EStatus.paid && e.payerId == m.id).fold(0.0, (s, e) => s + e.amount);
      final isFlaked = m.status == MStatus.flaked || (effectiveTreatPaidAsFlaked && m.status == MStatus.paid);
      final isAttendee = m.status == MStatus.attended || (!effectiveTreatPaidAsFlaked && m.status == MStatus.paid);

      if (isAttendee) {
        ledger.add(
          MemberSettlement(
            member: m,
            deposited: quota,
            reimbursedMidTrip: reimbursed,
            penaltyPaid: 0,
            subsidyReceived: subPerAtt,
            yieldReceived: yldPerAtt,
            finalPayout: perAtt,
            netDelta: perAtt - quota,
          ),
        );
      } else if (isFlaked) {
        final pPaid = quota * penalty;
        ledger.add(
          MemberSettlement(
            member: m,
            deposited: quota,
            reimbursedMidTrip: reimbursed,
            penaltyPaid: pPaid,
            subsidyReceived: 0,
            yieldReceived: 0,
            finalPayout: flakerRef,
            netDelta: flakerRef - quota,
          ),
        );
      } else {
        ledger.add(
          MemberSettlement(
            member: m,
            deposited: 0,
            reimbursedMidTrip: 0,
            penaltyPaid: 0,
            subsidyReceived: 0,
            yieldReceived: 0,
            finalPayout: 0,
            netDelta: 0,
          ),
        );
      }
    }

    return Settlement(
      deposits: effectiveDeposits,
      penalties: effectivePenalties,
      yieldEarned: yieldEarned,
      spent: spent,
      pool: pool,
      perAttendee: perAtt,
      flakerRefund: flakerRef,
      attendees: effectiveAttendees,
      flakers: effectiveFlakers,
      pendingCheckIns: pendingCheckIns,
      subsidyPerAttendee: subPerAtt,
      yieldPerAttendee: yldPerAtt,
      expenseSharePerAttendee: expPerAtt,
      netPerAttendee: netPerAtt,
      normalNetWithoutFlakers: normalNet,
      ledger: ledger,
      txSignature: txSignature,
    );
  }
}

class AppStore extends ChangeNotifier {
  final _rnd = Random(7);
  int _seq = 0;
  bool _disposed = false;
  final Set<Timer> _pendingTimers = {};
  String _id() => '${++_seq}';

  // sesión
  bool loggedIn = false, onboarded = false;
  String authMethod = '';
  String email = '', name = '';
  String wallet = '';
  double balance = 0;
  bool notifDeposits = true, notifVotes = true, faceIdPay = true;
  static const me = 'me';

  // ── Sesión con el servidor ──
  String? token;
  String userId = '';
  bool custodial = false; // wallet gestionada por Pernil (cuentas de Google o correo)
  Map<String, dynamic>? authConfig; // proveedores habilitados en el servidor
  double solPerUsd = 0.005;
  bool get live => token != null;

  /// Hay una wallet propia (Phantom, Solflare…) firmando los pagos.
  bool get walletConnected => live && !custodial;

  // ── Saldos on-chain ──
  double solBalance = 0;
  double usdcBalance = 0;
  String? walletProvider; // "Phantom", "Solflare"… o "Pernil" si es custodiada
  String? get explorerUrl => wallet.isEmpty ? null : 'https://explorer.solana.com/address/$wallet?cluster=devnet';
  bool balancesLoading = false;

  final List<Group> groups = [];
  final List<Activity> feed = [];
  Timer? _ticker, _poller, _retryTimer;
  int _retryAttempt = 0;
  bool syncing = false; // primera carga del modo conectado
  DateTime? lastSync;

  /// Código de invitación pendiente (leído del deep link /b/CODE en la URL).
  String? pendingInviteCode;

  // ── Backend ──
  final ApiClient api = ApiClient();
  BackendStatus backendStatus = BackendStatus.unknown;
  bool bootDone = true; // pasa a false solo mientras corre el primer chequeo
  String? backendError;

  /// Mensajes para mostrar al usuario desde cualquier pantalla (errores de fondo, avisos).
  final _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;
  void notify(String m) {
    if (!_disposed) _messages.add(m);
  }

  static const contacts = ['Ana López', 'Luis Pérez', 'Sofía Ruiz', 'Marco Díaz', 'Valeria Gil', 'Diego Mora', 'Carolina Paz'];

  bool _solanaInitStarted = false;

  String _shortTx(String? sig) => sig == null ? '' : (sig.length > 12 ? '${sig.substring(0, 12)}…' : sig);

  void log(Group g, String t, IconData i, {ActivityType type = ActivityType.info, String? txSignature}) {
    if (live) return; // en modo conectado los movimientos los escribe el servidor
    feed.insert(0, Activity(g.name, t, i, groupId: g.id, type: type, txSignature: txSignature));
  }

  // ════════════════════════════════════════════════════════════
  //  Conexión con el servidor
  // ════════════════════════════════════════════════════════════

  /// Consulta /api/status. Siempre termina (timeout corto) y libera la pantalla de arranque.
  /// Si falla, reintenta solo con espera progresiva (el plan gratuito de Render duerme el servidor).
  Future<void> checkBackend() async {
    if (_disposed) return;
    _retryTimer?.cancel();

    // Leer deep link /b/CODE de la URL (solo en web)
    if (kIsWeb && pendingInviteCode == null) {
      final path = Uri.base.path.toUpperCase();
      if (path.contains('/B/')) pendingInviteCode = _extractCode(path);
    }
    if (backendStatus == BackendStatus.unknown) bootDone = false;
    backendStatus = BackendStatus.checking;
    notifyListeners();
    try {
      final res = await api.getJson('/api/status', timeout: Duration(seconds: _retryAttempt == 0 ? 5 : 20));
      final connected = res['connected'] == true;
      backendStatus = connected ? BackendStatus.online : BackendStatus.offline;
      backendError = connected ? null : (res['error'] as String? ?? 'El servidor no pudo conectarse a Solana.');
    } on ApiException catch (e) {
      backendStatus = BackendStatus.offline;
      backendError = e.message;
    } finally {
      bootDone = true;
      if (!_disposed) notifyListeners();
    }
    if (backendStatus == BackendStatus.online) {
      _retryAttempt = 0;
      if (authConfig == null) unawaited(loadAuthConfig());
      if (live) unawaited(refreshAll());
    } else {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_disposed) return;
    final secs = const [4, 8, 15, 30, 30, 60][min(_retryAttempt, 5)];
    _retryAttempt++;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: secs), checkBackend);
  }

  Future<void> loadAuthConfig() async {
    try {
      authConfig = await api.authConfig();
      solPerUsd = _num(authConfig?['solPerUsd']) > 0 ? _num(authConfig!['solPerUsd']) : solPerUsd;
      notifyListeners();
    } on ApiException catch (_) {}
  }

  String? get googleClientId => authConfig?['google'] as String?;
  bool get emailLoginEnabled => authConfig?['email'] == true; // código por correo (Resend)
  /// Si aún no se sabe (servidor dormido), se asume disponible: no depende de servicios externos.
  bool get passwordLoginEnabled => authConfig == null || authConfig!['password'] == true;
  /// Google solo se muestra si el servidor lo tiene configurado (o si todavía no lo sabemos).
  bool get googleLoginVisible => authConfig == null || googleClientId != null;

  /// Mensaje entendible para cualquier error de la API.
  String errorText(Object e) {
    if (e is ApiException) {
      if (e.kind == ApiErrorKind.offline || e.kind == ApiErrorKind.timeout) {
        return 'El servidor no responde. Si estuvo inactivo, puede tardar un minuto en despertar: vuelve a intentar.';
      }
      return e.message;
    }
    return 'Algo salió mal. Intenta de nuevo.';
  }

  void _onApiError(Object e) {
    if (e is ApiException) {
      if (e.kind == ApiErrorKind.unauthorized && live) {
        notify('Tu sesión expiró. Vuelve a iniciar sesión.');
        unawaited(logout());
        return;
      }
      if (e.kind == ApiErrorKind.offline || e.kind == ApiErrorKind.timeout) {
        if (backendStatus != BackendStatus.offline) {
          backendStatus = BackendStatus.offline;
          notifyListeners();
          _scheduleRetry();
        }
      }
    }
  }

  // ════════════════════════════════════════════════════════════
  //  Sesión
  // ════════════════════════════════════════════════════════════

  static const _kToken = 'sy_token';
  static const _kCache = 'sy_cache';

  Future<void> setLang(AppLang lang) async {
    await L10n.save(lang);
    notifyListeners();
  }

  /// Restaura la sesión guardada y muestra la última copia de datos mientras llega el servidor.
  Future<void> restoreSession() async {
    await L10n.loadSaved();
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_kToken);
      if (saved == null) return;
      token = saved;
      api.token = saved;
      final cache = prefs.getString(_kCache);
      if (cache != null) _applySnapshot(jsonDecode(cache) as Map<String, dynamic>);
      loggedIn = true;
      onboarded = name.isNotEmpty;
      _startTimers();
    } catch (_) {
      // Sin almacenamiento disponible (modo privado, tests): se inicia sin sesión.
    }
  }

  Future<void> _persistSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (token == null) {
        await prefs.remove(_kToken);
        await prefs.remove(_kCache);
      } else {
        await prefs.setString(_kToken, token!);
      }
    } catch (_) {}
  }

  Map<String, dynamic>? _lastMe;
  List<dynamic> _lastGroups = const [], _lastActivity = const [];

  Future<void> _saveSnapshot() async {
    if (!live) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCache, jsonEncode({'me': _lastMe, 'groups': _lastGroups, 'activity': _lastActivity}));
    } catch (_) {}
  }

  void _applySnapshot(Map<String, dynamic> snap) {
    if (snap['me'] is Map<String, dynamic>) _applyMe(snap['me'] as Map<String, dynamic>);
    if (snap['groups'] is List) _applyGroups(snap['groups'] as List);
    if (snap['activity'] is List) _applyActivity(snap['activity'] as List);
  }

  Future<void> _startSession(Map<String, dynamic> res) async {
    token = res['token'] as String;
    api.token = token;
    _applyMe({'user': res['user']});
    loggedIn = true;
    onboarded = name.isNotEmpty;
    groups.clear();
    feed.clear();
    await _persistSession();
    _startTimers();
    notifyListeners();
    unawaited(refreshAll());
  }

  void _startTimers() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _poller ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (live && backendStatus != BackendStatus.offline) unawaited(refreshAll(quiet: true));
    });
  }

  void _applyMe(Map<String, dynamic> j) {
    _lastMe = {...?_lastMe, ...j};
    final u = j['user'] as Map<String, dynamic>?;
    if (u != null) {
      userId = u['id'] as String? ?? userId;
      name = u['name'] as String? ?? '';
      email = u['email'] as String? ?? '';
      authMethod = switch (u['provider']) { 'google' => 'Google', 'email' || 'password' => 'Correo', _ => 'Wallet' };
      final w = u['wallet'] as Map<String, dynamic>? ?? const {};
      wallet = w['address'] as String? ?? '';
      custodial = w['custodial'] == true;
      walletProvider = custodial ? 'Pernil' : (walletProvider == null || walletProvider == 'Pernil' ? 'Wallet' : walletProvider);
    }
    final b = j['balances'] as Map<String, dynamic>?;
    if (b != null) {
      solBalance = _num(b['sol']);
      usdcBalance = _num(b['usdc']);
      balance = usdcBalance;
    }
    if (j['solPerUsd'] != null) solPerUsd = _num(j['solPerUsd']);
  }

  void _applyGroups(List list) {
    _lastGroups = list;
    final seen = <String>{};
    for (final raw in list.cast<Map<String, dynamic>>()) {
      final code = raw['code'] as String;
      seen.add(code);
      _applyGroupJson(raw, notify: false);
    }
    groups.removeWhere((g) => g.live && !seen.contains(g.code));
  }

  Group _applyGroupJson(Map<String, dynamic> raw, {bool notify = true}) {
    final code = raw['code'] as String;
    final existing = groups.where((g) => g.code == code).firstOrNull;
    final g = existing ?? Group.fromServer(raw, userId);
    if (existing != null) existing.applyServer(raw, userId);
    if (existing == null) groups.insert(0, g);
    final i = _lastGroups.indexWhere((x) => x is Map && x['code'] == code);
    _lastGroups = [..._lastGroups];
    if (i >= 0) {
      _lastGroups[i] = raw;
    } else {
      _lastGroups.insert(0, raw);
    }
    if (notify) notifyListeners();
    return g;
  }

  void _applyActivity(List list) {
    _lastActivity = list;
    feed
      ..clear()
      ..addAll([for (final a in list.cast<Map<String, dynamic>>()) Activity.fromServer(a)]);
  }

  /// Trae perfil, saldos, botes y movimientos. Con [quiet] no muestra errores (sondeo periódico).
  Future<void> refreshAll({bool quiet = false}) async {
    if (!live || _disposed) return;
    if (!quiet && groups.isEmpty) {
      syncing = true;
      notifyListeners();
    }
    try {
      final results = await Future.wait([api.groups(), api.activity(), api.me()]);
      if (!live || _disposed) return;
      _applyGroups(results[0]['groups'] as List? ?? const []);
      _applyActivity(results[1]['items'] as List? ?? const []);
      _applyMe(results[2]);
      onboarded = name.isNotEmpty;
      lastSync = DateTime.now();
      if (backendStatus != BackendStatus.online) {
        backendStatus = BackendStatus.online;
        _retryAttempt = 0;
      }
      unawaited(_saveSnapshot());
    } catch (e) {
      _onApiError(e);
      if (!quiet && e is ApiException && e.kind != ApiErrorKind.unauthorized) notify(errorText(e));
    } finally {
      syncing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refreshMe() async {
    if (!live) return;
    balancesLoading = true;
    notifyListeners();
    try {
      _applyMe(await api.me());
      unawaited(_saveSnapshot());
    } catch (e) {
      _onApiError(e);
    } finally {
      balancesLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refreshGroup(Group g) async {
    if (!g.live) return;
    try {
      _applyGroupJson((await api.group(g.code))['group'] as Map<String, dynamic>);
    } catch (e) {
      _onApiError(e);
    }
  }

  Future<void> _refreshActivitySoon() async {
    try {
      final r = await api.activity();
      _applyActivity(r['items'] as List? ?? const []);
      if (!_disposed) notifyListeners();
    } catch (_) {}
  }

  /// Ejecuta una mutación del servidor sobre un bote. Devuelve el mensaje de error o null.
  Future<String?> _mutate(Group g, Future<Map<String, dynamic>> Function() call, {bool moneyMoved = false, bool report = true}) async {
    try {
      final res = await call();
      if (res['group'] is Map<String, dynamic>) _applyGroupJson(res['group'] as Map<String, dynamic>);
      unawaited(_refreshActivitySoon());
      if (moneyMoved) {
        unawaited(refreshMe());
        unawaited(refreshGroupVault(g)); // el saldo on-chain de la bóveda cambió
      }
      final failed = [
        if (res['payout'] is Map) res['payout'] as Map,
        ...((res['payouts'] as List?) ?? const []).whereType<Map>(),
      ].where((p) => p['status'] == 'failed');
      if (failed.isNotEmpty) notify('El pago quedó en cola: la red no respondió. Se reintentará automáticamente.');
      return null;
    } catch (e) {
      _onApiError(e);
      unawaited(refreshGroup(g)); // revierte cualquier cambio optimista
      final msg = errorText(e);
      if (report) notify(msg);
      return msg;
    }
  }

  // ── Inicio de sesión ──

  /// Conecta Phantom/Solflare/Backpack y prueba la propiedad de la wallet firmando un mensaje.
  Future<String?> signInWithWallet() async {
    final detection = SolanaWeb.detect();
    if (detection['found'] != true) return 'NO_WALLET';
    final conn = await SolanaWeb.connect();
    if (conn['connected'] != true || conn['publicKey'] == null) return (conn['error'] as String?) ?? 'No se pudo conectar la wallet';
    final address = conn['publicKey'] as String;
    try {
      final n = await api.walletNonce(address);
      final signed = await SolanaWeb.signMessage(n['message'] as String);
      final sig = signed['signature'] as String?;
      if (sig == null) {
        final err = (signed['error'] as String?) ?? '';
        return RegExp('reject|cancel|denied', caseSensitive: false).hasMatch(err) ? 'Cancelaste la firma en tu wallet' : 'No se pudo firmar: $err';
      }
      final res = await api.walletVerify(address, n['nonce'] as String, sig);
      walletProvider = (conn['provider'] as String?) ?? 'Wallet';
      await _startSession(res);
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  Future<String?> signInWithGoogle() async {
    final clientId = googleClientId;
    if (clientId == null) return 'El inicio con Google no está configurado';
    final r = await SolanaWeb.googleAccessToken(clientId);
    final tokenG = r['accessToken'] as String?;
    if (tokenG == null) return r['cancelled'] == true ? null : (r['error'] as String? ?? 'No se pudo iniciar con Google');
    try {
      await _startSession(await api.googleAuth(tokenG));
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  /// Crea una cuenta con correo y contraseña. Devuelve el error o null.
  Future<String?> registerWithPassword(String mail, String password, String fullName) async {
    try {
      await _startSession(await api.register(mail.trim(), password, fullName.trim()));
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  Future<String?> loginWithPassword(String mail, String password) async {
    try {
      await _startSession(await api.login(mail.trim(), password));
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  /// Envía el código por correo. Devuelve {error} o {devCode?}.
  Future<Map<String, String?>> startEmailLogin(String mail) async {
    try {
      final r = await api.emailStart(mail.trim());
      return {'devCode': r['devCode'] as String?};
    } catch (e) {
      _onApiError(e);
      return {'error': errorText(e)};
    }
  }

  Future<String?> verifyEmailLogin(String mail, String code) async {
    try {
      await _startSession(await api.emailVerify(mail.trim(), code.trim()));
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  /// Inicializa listeners de wallet: si la cuenta de la extensión cambia, se cierra la sesión de esa wallet.
  Future<void> initSolana() async {
    if (_solanaInitStarted || _disposed) return;
    _solanaInitStarted = true;
    SolanaWeb.setBackendBase(api.baseUrl);
    SolanaWeb.registerEventListeners(
      onAccountChanged: (newPubkey) {
        if (_disposed || !walletConnected) return;
        if (newPubkey != null && newPubkey.isNotEmpty && newPubkey != wallet) {
          notify('Cambiaste de cuenta en tu wallet. Inicia sesión de nuevo con la cuenta nueva.');
          unawaited(logout());
        }
      },
      onDisconnected: () {},
    );
    // Reconecta en silencio la wallet de una sesión guardada para poder firmar pagos.
    final res = await SolanaWeb.autoConnect();
    if (_disposed) return;
    if (res['connected'] == true && walletConnected) {
      walletProvider = (res['provider'] as String?) ?? walletProvider;
      notifyListeners();
    }
  }

  /// Saldos de la wallet (en modo conectado los consulta el servidor).
  Future<void> refreshWalletBalance() => refreshMe();

  /// Pide fondos de prueba de devnet al servidor (USDC acuñado o SOL para comisiones).
  Future<String?> requestFaucet(String currency) async {
    try {
      final r = await api.faucet(currency);
      unawaited(refreshMe());
      unawaited(_refreshActivitySoon());
      notify('Recibiste ${r['amount']} de prueba');
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  // ---------- auth (demo local) ----------
  void login(String method, {String mail = ''}) {
    authMethod = method;
    email = mail.trim().isEmpty ? 'alex@pernil.app' : mail.trim();
    wallet = List.generate(44, (_) => '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'[_rnd.nextInt(58)]).join();
    loggedIn = true;
    notifyListeners();
  }

  void finishProfile(String n) {
    if (live) {
      unawaited(saveName(n));
      return;
    }
    final fallback = email.contains('@') && !email.startsWith('alex@') ? email.split('@').first : 'Alex';
    name = n.trim().isEmpty ? fallback : n.trim();
    balance = 250;
    _seed();
    onboarded = true;
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  /// Guarda el nombre en el servidor (primer ingreso o edición de perfil).
  Future<String?> saveName(String n) async {
    final clean = n.trim();
    if (clean.isEmpty) return 'Escribe tu nombre';
    try {
      final r = await api.updateMe(clean);
      _applyMe(r);
      onboarded = true;
      unawaited(refreshAll(quiet: true));
      notifyListeners();
      return null;
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
  }

  /// Acceso directo en 1 clic para evaluar la demo sin registro previo.
  void enterDemo() {
    login('Demo rápida', mail: 'alex@pernil.app');
    finishProfile('Alex Rivera');
  }

  void updateProfile(String n) {
    if (live) {
      unawaited(saveName(n).then((err) => err == null ? null : notify(err)));
      return;
    }
    if (n.trim().isNotEmpty) name = n.trim();
    for (final g in groups) {
      final idx = g.members.indexWhere((m) => m.id == me);
      if (idx != -1) {
        final prev = g.members[idx].status;
        g.members[idx] = Member(me, name, prev);
      }
    }
    notifyListeners();
  }

  Future<void> logout({bool skipBridgeDisconnect = false}) async {
    final hadWallet = walletConnected;
    _ticker?.cancel();
    _ticker = null;
    _poller?.cancel();
    _poller = null;
    for (final t in _pendingTimers) {
      t.cancel();
    }
    _pendingTimers.clear();
    loggedIn = onboarded = false;
    token = null;
    api.token = null;
    userId = '';
    custodial = false;
    authMethod = '';
    email = '';
    name = '';
    wallet = '';
    balance = 0;
    walletProvider = null;
    solBalance = 0;
    usdcBalance = 0;
    _lastMe = null;
    _lastGroups = _lastActivity = const [];
    _seq = 0;
    notifDeposits = notifVotes = faceIdPay = true;
    groups.clear();
    feed.clear();
    notifyListeners();
    await _persistSession();
    if (hadWallet && !skipBridgeDisconnect) await SolanaWeb.disconnect();
  }

  // 1 segundo real = 1 hora de rendimiento en la demo; en modo conectado se interpola el valor real.
  void _tick() {
    if (_disposed || groups.isEmpty) return;
    var changed = false;
    for (final g in groups) {
      if (g.settled != null) continue;
      if (g.live) {
        g.tickYield();
        changed = true;
      } else if (g.vault > 0) {
        g.yieldEarned += g.vault * g.apy / 365 / 24;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void fastForward(Group g, int days) {
    if (g.settled != null) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.fastForward(g.code, days)));
      return;
    }
    g.yieldEarned += g.vault * g.apy / 365 * days;
    log(g, 'Simulaste +$days días: el bote generó más rendimiento', Icons.fast_forward, type: ActivityType.yield);
    notifyListeners();
  }

  void setProtocol(Group g, String protocol) {
    if (g.settled != null || g.protocol == protocol) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.setProtocol(g.code, protocol)));
      return;
    }
    g.protocol = protocol;
    g.apy = protocol == 'Kamino' ? 0.078 : 0.065;
    log(g, 'Estrategia actualizada a $protocol (${(g.apy * 100).toStringAsFixed(1)}% anual)', Icons.swap_horiz, type: ActivityType.yield);
    notifyListeners();
  }

  void update(VoidCallback f) {
    f();
    notifyListeners();
  }

  // ---------- wallet ----------
  void addFunds(double v) {
    balance += v;
    notifyListeners();
  }

  // ---------- grupos ----------
  String _code() => List.generate(6, (_) => 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'[_rnd.nextInt(31)]).join();

  Group createGroup({
    required String name,
    required String kind,
    required double quota,
    required double penalty,
    required String protocol,
    required DateTime date,
    required List<String> invite,
    bool payNow = false,
    String currency = 'USDC',
  }) {
    final canPay = !walletConnected && payNow && balance >= quota;
    if (canPay) balance -= quota;
    final g = Group(
      id: _id(),
      code: _code(),
      name: name,
      kind: kind,
      quota: quota,
      penalty: penalty,
      apy: protocol == 'Kamino' ? .078 : .065,
      protocol: protocol,
      date: date,
      members: [Member(me, this.name, canPay ? MStatus.paid : MStatus.invited), for (final c in invite) Member(_id(), c)],
      currency: currency,
    );
    g.polls.add(Poll(_id(), '¿Qué fecha les cuadra mejor?', ['Viernes', 'Sábado', 'Domingo']));
    groups.insert(0, g);
    log(
      g,
      canPay
          ? 'Creaste el bote, aportaste ${usd(quota)} e invitaste a ${invite.length} amigos'
          : 'Creaste el bote e invitaste a ${invite.length} amigos',
      Icons.group_add,
      type: canPay ? ActivityType.deposit : ActivityType.info,
    );
    notifyListeners();
    return g;
  }

  /// Crea el bote en el servidor (con su bóveda on-chain). Devuelve el grupo o lanza el mensaje de error.
  Future<Group> createGroupLive({
    required String name,
    required String kind,
    required double quota,
    required double penalty,
    required String protocol,
    required DateTime date,
    String currency = 'USDC',
  }) async {
    try {
      final r = await api.createGroup({
        'name': name, 'kind': kind, 'quota': quota, 'penalty': penalty, 'protocol': protocol,
        'date': date.toUtc().toIso8601String(), 'currency': currency,
      });
      final g = _applyGroupJson(r['group'] as Map<String, dynamic>);
      unawaited(_refreshActivitySoon());
      return g;
    } catch (e) {
      _onApiError(e);
      throw errorText(e);
    }
  }

  /// Vista pública de un bote por código (para el enlace de invitación).
  Future<Map<String, dynamic>> previewLive(String rawCode) async {
    final c = _extractCode(rawCode);
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(c)) throw 'El código tiene 6 letras o números';
    try {
      return await api.publicGroup(c);
    } catch (e) {
      _onApiError(e);
      throw errorText(e);
    }
  }

  /// Se une a un bote real. Si ya es miembro, devuelve el grupo igual.
  Future<Group> joinLive(String rawCode) async {
    final c = _extractCode(rawCode);
    try {
      final r = await api.joinGroup(c);
      final g = _applyGroupJson(r['group'] as Map<String, dynamic>);
      unawaited(_refreshActivitySoon());
      return g;
    } catch (e) {
      _onApiError(e);
      throw errorText(e);
    }
  }

  // ── Cobros reales ──

  /// Pago firmado con la wallet propia: el servidor arma la transacción, la wallet firma y el servidor verifica.
  Future<String?> payWithWallet(Group g) async {
    Map<String, dynamic> prep;
    try {
      prep = await api.depositPrepare(g.code);
    } catch (e) {
      _onApiError(e);
      return errorText(e);
    }
    final signed = await SolanaWeb.signAndSendSerialized(prep['transaction'] as String);
    if (signed['success'] != true) return (signed['error'] as String?) ?? 'No se pudo firmar el pago';
    final reference = prep['reference'] as String;
    // La red puede tardar en mostrar la transacción: se reintenta la verificación.
    for (var i = 0; i < 4; i++) {
      final err = await _mutate(g, () => api.depositConfirm(g.code, reference, signature: signed['signature'] as String), moneyMoved: true, report: false);
      if (err == null) return null;
      if (!err.contains('aún no aparece')) return err;
      await Future.delayed(const Duration(seconds: 3));
    }
    return 'Tu pago se envió y lo seguimos verificando. Aparecerá en unos segundos.';
  }

  /// Pago con el saldo de la cuenta Pernil (wallet custodiada).
  Future<String?> payCustodial(Group g) => _mutate(g, () => api.depositCustodial(g.code), moneyMoved: true, report: false);

  /// Enlace de cobro Solana Pay para pagar desde otra wallet (QR).
  Future<Map<String, dynamic>> createPayLink(Group g) async {
    try {
      return await api.depositLink(g.code);
    } catch (e) {
      _onApiError(e);
      throw errorText(e);
    }
  }

  /// Comprueba si llegó el pago de un enlace. true = confirmado.
  Future<bool> checkPayLink(Group g, String reference) async {
    try {
      final r = await api.depositConfirm(g.code, reference);
      if (r['group'] is Map<String, dynamic>) _applyGroupJson(r['group'] as Map<String, dynamic>);
      if (r['status'] == 'confirmed') {
        unawaited(refreshMe());
        unawaited(refreshGroupVault(g));
        unawaited(_refreshActivitySoon());
        return true;
      }
    } catch (e) {
      _onApiError(e);
    }
    return false;
  }

  /// Saldo real de la bóveda en la cadena.
  Future<void> refreshGroupVault(Group g) async {
    if (!g.live || g.vaultLoading) return;
    g.vaultLoading = true;
    g.vaultError = null;
    notifyListeners();
    try {
      final r = await api.vault(g.code);
      g.onchainVault = _num(r['balance']);
      g.bovedaPublicKey = r['address'] as String? ?? g.bovedaPublicKey;
    } catch (e) {
      _onApiError(e);
      g.vaultError = errorText(e);
    } finally {
      g.vaultLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Group? previewByCode(String rawCode) {
    final c = _extractCode(rawCode);
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(c)) return null;
    final existing = groups.where((g) => g.code == c).firstOrNull;
    if (existing != null) return existing;
    return Group(
      id: 'preview_$c',
      code: c,
      name: c == 'SOFI26' ? 'Cumple de Sofi' : 'Escapada $c',
      kind: c == 'SOFI26' ? 'cumple' : 'escapada',
      quota: 40,
      penalty: .5,
      apy: .065,
      protocol: 'Lulo',
      date: DateTime.now().add(const Duration(days: 9)),
      members: [Member('p1', 'Sofía Ruiz', MStatus.paid), Member('p2', 'Valeria Gil', MStatus.paid), Member(me, name)],
    );
  }

  String _extractCode(String raw) {
    final t = raw.trim().toUpperCase();
    if (t.contains('/B/')) return t.split('/B/').last.replaceAll(RegExp(r'[^A-Z0-9]'), '').padRight(6).substring(0, 6).trim();
    return t;
  }

  Group? joinByCode(String rawCode) {
    final c = _extractCode(rawCode);
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(c)) return null;
    final existing = groups.where((g) => g.code == c).firstOrNull;
    if (existing != null) return existing;
    final g = Group(
      id: _id(),
      code: c,
      name: c == 'SOFI26' ? 'Cumple de Sofi' : 'Escapada $c',
      kind: c == 'SOFI26' ? 'cumple' : 'escapada',
      quota: 40,
      penalty: .5,
      apy: .065,
      protocol: 'Lulo',
      date: DateTime.now().add(const Duration(days: 9)),
      members: [Member(_id(), 'Sofía Ruiz', MStatus.paid), Member(_id(), 'Valeria Gil', MStatus.paid), Member(me, name)],
    );
    final p = Poll(_id(), '¿Dónde celebramos?', ['Karaoke', 'Rooftop', 'Asado en casa'], authorId: g.members[0].id);
    p.options[1].voters.addAll([g.members[0].id, g.members[1].id]);
    g.polls.add(p);
    groups.insert(0, g);
    log(g, 'Te uniste al bote con el código $c', Icons.login, type: ActivityType.info);
    notifyListeners();
    return g;
  }

  void deposit(Group g, {bool fromWallet = false, double? solSpent, double? usdcSpent, String? txSignature}) {
    if (g.settled != null) return;
    final m = g.member(me);
    if (m.status != MStatus.invited) return;

    if (fromWallet) {
      m.status = MStatus.paid;
      if (txSignature != null) {
        final currLabel = g.currency == 'USDC' ? '${usdcSpent?.toStringAsFixed(2) ?? "?"} USDC' : '${solSpent?.toStringAsFixed(4) ?? "?"} SOL';
        log(
          g,
          'Aportaste ${usd(g.quota)} via Solana ($currLabel) · TX: ${_shortTx(txSignature)}',
          Icons.savings,
          type: ActivityType.deposit,
          txSignature: txSignature,
        );
      } else {
        log(g, 'Aportaste ${usd(g.quota)} → ya rinde en ${g.protocol}', Icons.savings, type: ActivityType.deposit);
      }
    } else {
      if (balance < g.quota) return;
      balance -= g.quota;
      m.status = MStatus.paid;
      log(g, 'Aportaste ${usd(g.quota)} → ya rinde en ${g.protocol}', Icons.savings, type: ActivityType.deposit);
    }
    notifyListeners();
  }

  void simulateFriendsPay(Group g) {
    if (g.settled != null || g.live) return;
    var n = 0;
    for (final m in g.members.where((m) => m.id != me && m.status == MStatus.invited)) {
      m.status = MStatus.paid;
      n++;
    }
    if (n > 0) log(g, '$n amigos aportaron su cuota al bote', Icons.groups, type: ActivityType.deposit);
    notifyListeners();
  }

  void inviteMore(Group g, List<String> people) {
    if (g.settled != null || people.isEmpty || g.live) return;
    g.members.addAll([for (final c in people) Member(_id(), c)]);
    log(g, 'Invitaste a ${people.join(', ')}', Icons.person_add, type: ActivityType.info);
    notifyListeners();
  }

  String? cancel(Group g, String uid, {String? refundTxSignature, double? refundedSOL}) {
    if (g.settled != null) return 'Este bote ya fue cerrado';
    final m = g.maybeMember(uid);
    if (m == null || m.status != MStatus.paid) return 'Solo aplica para aportes confirmados';
    final refund = g.quota * (1 - g.penalty);
    if (g.vault < refund) {
      return 'El bote ya cubrió gastos con estos fondos y no permite cancelar';
    }
    m.status = MStatus.flaked;
    if (!walletConnected && uid == me) balance += refund;
    final txInfo = refundTxSignature != null ? ' · TX: ${_shortTx(refundTxSignature)}' : '';
    log(
      g,
      '${uid == me ? 'Cancelaste asistencia' : '${m.name} canceló'}: ${usd(g.quota * g.penalty)} retenidos para el grupo$txInfo',
      Icons.cancel,
      type: ActivityType.penalty,
      txSignature: refundTxSignature,
    );
    notifyListeners();
    return null;
  }

  /// Cancelar asistencia (propia o, para quien creó el bote, la de otro): reembolso on-chain desde la bóveda.
  Future<String?> cancelAsync(Group g, String uid) async {
    if (!g.live) return cancel(g, uid);
    return _mutate(g, () => api.cancel(g.code, userId: uid == me ? null : uid), moneyMoved: true, report: false);
  }

  // ---------- votos ----------
  Poll createPoll(Group g, String q, List<String> opts) {
    if (g.live) {
      unawaited(_mutate(g, () => api.createPoll(g.code, q, opts)));
      return Poll('pending', q, opts, authorId: me);
    }
    final p = Poll(_id(), q, opts, authorId: me);
    for (final m in g.members.where((m) => m.id != me && m.status != MStatus.invited)) {
      if (_rnd.nextBool()) p.options[_rnd.nextInt(opts.length)].voters.add(m.id);
    }
    g.polls.insert(0, p);
    log(g, 'Nueva votación: $q', Icons.how_to_vote, type: ActivityType.vote);
    notifyListeners();
    return p;
  }

  void vote(Poll p, int i) {
    if (p.closed || i < 0 || i >= p.options.length) return;
    final already = p.options[i].voters.contains(me);
    for (final o in p.options) {
      o.voters.remove(me);
    }
    if (!already) p.options[i].voters.add(me);
    notifyListeners(); // optimista: el servidor confirma o revierte
    final g = groups.where((x) => x.polls.contains(p)).firstOrNull;
    if (g != null && g.live) unawaited(_mutate(g, () => api.vote(g.code, p.id, i)));
  }

  void closePoll(Group g, Poll p) {
    if (p.closed || g.settled != null) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.closePoll(g.code, p.id)));
      return;
    }
    p.closed = true;
    final msg = p.total == 0
        ? 'Votación cerrada sin votos: ${p.question}'
        : p.isTie
        ? 'Empate (${p.winners.map((w) => w.text).join(' · ')}) en: ${p.question}'
        : 'Ganó «${p.winner.text}» en: ${p.question}';
    log(g, msg, Icons.emoji_events, type: ActivityType.vote);
    notifyListeners();
  }

  // ---------- gastos ----------
  String? addExpense(Group g, String desc, double amount, String cat, {bool hasReceipt = true}) {
    if (g.settled != null) return 'Este bote ya fue cerrado';
    final mine = g.maybeMember(me)?.status;
    if (mine != MStatus.paid && mine != MStatus.attended) {
      return 'Primero aporta tu cuota para pedir reembolsos';
    }
    if (amount <= 0) return 'Ingresa un monto mayor a \$0';
    if (amount > g.vault) return 'El monto supera el saldo disponible en el bote (${usd(g.vault)})';
    final e = Expense(_id(), me, desc, amount, cat, hasReceipt: hasReceipt)..yes.add(me);
    g.expenses.insert(0, e);
    log(g, 'Solicitaste reembolso: $desc (${usd(amount)})', Icons.receipt_long, type: ActivityType.expense);
    notifyListeners();
    if (g.needed <= 1) {
      _resolve(g, e);
      return null;
    }
    late final Timer t;
    t = Timer(const Duration(seconds: 2), () {
      _pendingTimers.remove(t);
      if (_disposed || !loggedIn || g.settled != null || !groups.contains(g)) return;
      for (final m in g.members.where((m) => m.id != me && (m.status == MStatus.paid || m.status == MStatus.attended))) {
        if (e.yes.length >= g.needed) break;
        e.yes.add(m.id);
      }
      _resolve(g, e);
    });
    _pendingTimers.add(t);
    return null;
  }

  /// Pide un reembolso de gasto en el servidor. Devuelve el error o null.
  Future<String?> addExpenseLive(Group g, String desc, double amount, String cat, {bool hasReceipt = true}) =>
      _mutate(g, () => api.addExpense(g.code, {'desc': desc, 'amount': amount, 'category': cat, 'hasReceipt': hasReceipt}), moneyMoved: true, report: false);

  void approveExpenseDemo(Group g, Expense e) {
    if (g.settled != null || e.status != EStatus.pending || g.live) return;
    for (final m in g.members.where((m) => m.status == MStatus.paid || m.status == MStatus.attended)) {
      if (e.yes.length >= g.needed) break;
      e.yes.add(m.id);
    }
    _resolve(g, e);
  }

  void voteExpense(Group g, Expense e, bool ok) {
    if (e.status != EStatus.pending || g.settled != null) return;
    final mine = g.maybeMember(me)?.status;
    if (mine != MStatus.paid && mine != MStatus.attended) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.voteExpense(g.code, e.id, ok), moneyMoved: true));
      return;
    }
    (ok ? e.yes : e.no).add(me);
    (ok ? e.no : e.yes).remove(me);
    _resolve(g, e);
  }

  void _resolve(Group g, Expense e) {
    if (e.status != EStatus.pending) return;
    if (e.no.length >= g.needed) {
      e.status = EStatus.rejected;
      log(g, 'Gasto rechazado: ${e.desc}', Icons.block, type: ActivityType.expense);
    } else if (e.yes.length >= g.needed) {
      if (g.vault < e.amount) {
        log(g, 'Aprobado, pero faltan ${usd(e.amount - g.vault)} en el bote para ${e.desc}', Icons.warning, type: ActivityType.expense);
      } else {
        e.status = EStatus.paid;
        final payerName = g.maybeMember(e.payerId)?.name ?? 'Integrante';
        if (e.payerId == me) balance += e.amount;
        log(g, 'Reembolsados ${usd(e.amount)} a $payerName por ${e.desc}', Icons.bolt, type: ActivityType.expense);
      }
    }
    notifyListeners();
  }

  // ---------- check-in y cierre ----------
  void openCheckIn(Group g) {
    if (g.settled != null) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.openCheckIn(g.code)));
      return;
    }
    g.checkInOpen = true;
    log(g, 'Confirmación de asistencia habilitada', Icons.place, type: ActivityType.info);
    notifyListeners();
  }

  void checkIn(Group g, String uid) {
    if (g.settled != null) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.checkIn(g.code, userId: uid == me ? null : uid)));
      return;
    }
    final m = g.maybeMember(uid);
    if (m != null && m.status == MStatus.paid) m.status = MStatus.attended;
    if (uid == me) log(g, 'Confirmaste tu asistencia al plan', Icons.check_circle, type: ActivityType.deposit);
    notifyListeners();
  }

  void checkInAll(Group g) {
    if (g.settled != null) return;
    if (g.live) {
      unawaited(_mutate(g, () => api.checkIn(g.code, all: true)));
      return;
    }
    if (!g.checkInOpen) g.checkInOpen = true;
    var count = 0;
    for (final m in g.by(MStatus.paid).toList()) {
      m.status = MStatus.attended;
      count++;
    }
    if (count > 0) log(g, '$count asistentes confirmaron llegada', Icons.check_circle, type: ActivityType.deposit);
    notifyListeners();
  }

  Settlement closeAndSettle(Group g, {String? txSignature, double? settledSOL}) {
    if (g.settled != null) return g.settled!;
    if (g.by(MStatus.attended).isEmpty) return g.computeSettlement(projectPendingAsFlaked: true);
    // Quien pagó pero no confirmó asistencia cuenta como cancelación
    for (final m in g.by(MStatus.paid).toList()) {
      m.status = MStatus.flaked;
      if (m.id == me) balance += g.quota * (1 - g.penalty);
    }
    final s = g.computeSettlement(projectPendingAsFlaked: true, txSignature: txSignature);
    g.settled = s;
    if (g.maybeMember(me)?.status == MStatus.attended) balance += s.perAttendee;
    final txSuffix = txSignature != null ? ' · ${settledSOL?.toStringAsFixed(4) ?? ''} SOL · TX: ${_shortTx(txSignature)}' : '';
    log(
      g,
      'Bote cerrado: ${usd(s.perAttendee)} enviados a cada asistente$txSuffix',
      Icons.celebration,
      type: ActivityType.settlement,
      txSignature: txSignature,
    );
    notifyListeners();
    return s;
  }

  /// Cierre real: el servidor reparte desde la bóveda. Devuelve el error o null.
  Future<String?> settleLive(Group g) => _mutate(g, () => api.settle(g.code), moneyMoved: true, report: false);

  double get totalYield => groups.fold(0.0, (a, g) => a + g.yieldEarned);
  double get lockedInGroups => groups.where((g) => g.settled == null).fold(0.0, (a, g) {
    final s = g.maybeMember(me)?.status ?? MStatus.invited;
    return a + (s == MStatus.paid || s == MStatus.attended ? g.quota : 0);
  });
  double get totalPortfolio => balance + lockedInGroups + totalYield;
  int get activeGroupsCount => groups.where((g) => g.settled == null).length;
  int get totalActionItems => groups.fold(0, (sum, g) {
    if (g.settled != null) return sum;
    final mine = g.maybeMember(me)?.status;
    final needPay = mine == MStatus.invited ? 1 : 0;
    final needCheckIn = g.checkInOpen && mine == MStatus.paid ? 1 : 0;
    return sum + needPay + needCheckIn + g.pendingVotesFor(me) + g.pendingApprovalsFor(me);
  });
  int get reliabilityScore {
    final flaked = groups.where((g) => g.maybeMember(me)?.status == MStatus.flaked).length;
    final settledOrAttended = groups.where((g) {
      final st = g.maybeMember(me)?.status;
      return st == MStatus.attended || st == MStatus.paid;
    }).length;
    final total = flaked + settledOrAttended;
    if (total == 0) return 100;
    return ((settledOrAttended / total) * 100).round();
  }

  void _seed() {
    final g = Group(
      id: _id(),
      code: 'TULUM7',
      name: 'Viaje a Tulum',
      kind: 'viaje',
      quota: 100,
      penalty: .5,
      apy: .065,
      protocol: 'Lulo',
      date: DateTime.now().add(const Duration(days: 24)),
      members: [
        Member(me, name, MStatus.paid),
        Member(_id(), 'Ana López', MStatus.paid),
        Member(_id(), 'Luis Pérez', MStatus.paid),
        Member(_id(), 'Sofía Ruiz'),
        Member(_id(), 'Marco Díaz', MStatus.paid),
      ],
    );
    balance -= 100;
    g.yieldEarned = 1.84;
    final p = Poll(_id(), '¿Qué hotel reservamos?', ['Selina', 'Airbnb cerca del cenote', 'Hostal centro'], authorId: g.members[1].id);
    p.options[1].voters.addAll([g.members[1].id, g.members[2].id]);
    p.options[0].voters.add(g.members[4].id);
    g.polls.add(p);
    final done = Poll(_id(), '¿Destino?', ['Tulum', 'Cartagena', 'Medellín'], authorId: me);
    done.options[0].voters.addAll([me, g.members[1].id, g.members[4].id]);
    done.options[1].voters.add(g.members[2].id);
    done.closed = true;
    g.polls.add(done);
    final e = Expense(_id(), g.members[1].id, 'Seña del hotel', 120, 'Alojamiento')..yes.addAll([g.members[1].id, g.members[2].id]);
    g.expenses.add(e);
    groups.add(g);
    log(g, 'Ana solicitó reembolso por la seña del hotel', Icons.receipt_long, type: ActivityType.expense);
    log(g, 'Ganó «Tulum» como destino del viaje', Icons.emoji_events, type: ActivityType.vote);
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _poller?.cancel();
    _retryTimer?.cancel();
    _messages.close();
    for (final t in _pendingTimers) {
      t.cancel();
    }
    _pendingTimers.clear();
    super.dispose();
  }
}

int daysUntil(DateTime target) {
  final now = DateUtils.dateOnly(DateTime.now());
  final day = DateUtils.dateOnly(target);
  return day.difference(now).inDays;
}

String formatCountdown(DateTime target) {
  final d = daysUntil(target);
  if (d > 1) return 'En $d días';
  if (d == 1) return 'Mañana';
  if (d == 0) return 'Es hoy';
  return 'Hace ${d.abs()} d';
}

String usd(num v, [int d = 2]) => '\$${v.toStringAsFixed(d)}';

class Store extends InheritedNotifier<AppStore> {
  const Store({super.key, required AppStore store, required super.child}) : super(notifier: store);
  static AppStore of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Store>()!.notifier!;
}
