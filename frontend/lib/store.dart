import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'api.dart';
import 'solana_web.dart';

// Estado en memoria + sincronización best-effort con el backend (vault on-chain).
// Si el backend no responde, la app sigue funcionando con datos locales.

enum MStatus { invited, paid, flaked, attended }

enum ActivityType { deposit, yield, vote, expense, penalty, settlement, info }

/// `unknown`: todavía no se consultó el backend (p. ej. en tests que montan la app sin `main`).
enum BackendStatus { unknown, checking, online, offline }

/// Estado de creación del bote en el backend.
enum SyncState { none, pending, synced, failed }

class Member {
  final String id, name;
  MStatus status;
  Member(this.id, this.name, [this.status = MStatus.invited]);
}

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
  final DateTime at = DateTime.now();
  Expense(this.id, this.payerId, this.desc, this.amount, this.category, {this.hasReceipt = true});
}

class Activity {
  final String groupId, group, text;
  final IconData icon;
  final ActivityType type;
  final String? txSignature;
  String? get explorerUrl => txSignature == null ? null : 'https://explorer.solana.com/tx/$txSignature?cluster=devnet';
  final DateTime at = DateTime.now();
  Activity(this.group, this.text, this.icon, {this.groupId = '', this.type = ActivityType.info, this.txSignature});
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

  // ── Sincronización con el backend ──
  int? boteId; // id del bote en el servidor (null = no sincronizado)
  String? bovedaPublicKey; // dirección Solana de la bóveda del bote
  SyncState syncState = SyncState.none;
  String? syncError;
  double? onchainVault; // saldo USDC leído del servidor
  bool vaultLoading = false;
  String? vaultError;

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

  int pendingVotesFor(String uid) => polls.where((p) => !p.closed && p.voteOf(uid) == null).length;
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

  // ── Solana wallet real ──
  bool walletConnected = false; // ¿Phantom/Solflare conectado?
  double solBalance = 0; // Balance SOL real
  double usdcBalance = 0; // Balance USDC real (si aplica)
  String? walletProvider; // "Phantom", "Solflare", etc.
  String? explorerUrl; // Link al explorer de esta wallet

  final List<Group> groups = [];
  final List<Activity> feed = [];
  Timer? _ticker;

  /// Código de invitación pendiente (leído del deep link /b/CODE en la URL).
  String? pendingInviteCode;

  // ── Backend (vault) ──
  final ApiClient api = ApiClient();
  BackendStatus backendStatus = BackendStatus.unknown;
  bool bootDone = true; // pasa a false solo mientras corre el primer chequeo
  String? backendError;

  /// Consulta /api/status. Siempre termina (timeout corto) y libera la pantalla de arranque.
  Future<void> checkBackend() async {
    if (_disposed) return;

    // Leer deep link /b/CODE de la URL (solo en web)
    if (kIsWeb && pendingInviteCode == null) {
      final path = Uri.base.path.toUpperCase();
      if (path.contains('/B/')) {
        pendingInviteCode = _extractCode(path);
      }
    }
    // Solo el primer chequeo bloquea con la pantalla de arranque; los reintentos usan el banner.
    if (backendStatus == BackendStatus.unknown) bootDone = false;
    backendStatus = BackendStatus.checking;
    notifyListeners();
    try {
      final res = await api.getJson('/api/status', timeout: const Duration(seconds: 5));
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
  }

  /// Crea el bote en el servidor para un grupo local. No bloquea la UI: el estado queda en [Group.syncState].
  Future<void> syncGroupToBackend(Group g) async {
    if (_disposed || g.boteId != null || g.syncState == SyncState.pending) return;
    g.syncState = SyncState.pending;
    g.syncError = null;
    notifyListeners();
    try {
      final res = await api.postJson('/api/bote/crear', {'nombre': g.name, 'depositoUsdc': g.quota, 'multaPct': (g.penalty * 100).round(), 'currency': g.currency});
      g.boteId = (res['boteId'] as num).toInt();
      g.bovedaPublicKey = res['boveda'] as String?;
      g.syncState = SyncState.synced;
      backendStatus = BackendStatus.online;
    } on ApiException catch (e) {
      g.syncState = SyncState.failed;
      g.syncError = _friendlyBackendError(e);
      if (e.kind == ApiErrorKind.offline || e.kind == ApiErrorKind.timeout) backendStatus = BackendStatus.offline;
    }
    if (!_disposed) notifyListeners();
  }

  /// Traduce errores técnicos del servidor a un mensaje entendible para el usuario.
  String _friendlyBackendError(ApiException e) {
    final m = e.message;
    if (e.kind == ApiErrorKind.server && (m.contains('Simulation failed') || m.contains('/api/setup'))) {
      return 'El servidor aún no está listo para crear botes (falta configuración de SOL o USDC).';
    }
    return m;
  }

  /// Lee el saldo real del bote (SOL o USDC según moneda del grupo).
  /// Si el servidor reinició y perdió el bote, lo marca para re-sincronizar.
  Future<void> refreshGroupVault(Group g) async {
    final id = g.boteId;
    if (_disposed || id == null || g.vaultLoading) return;
    g.vaultLoading = true;
    g.vaultError = null;
    notifyListeners();
    try {
      final res = await api.boteBalance(id);
      // Leer el campo de balance correcto según la moneda del grupo
      if (g.currency == 'SOL') {
        g.onchainVault = (res['solBalance'] as num?)?.toDouble() ?? 0;
      } else {
        g.onchainVault = (res['usdcBalance'] as num?)?.toDouble() ?? 0;
      }
    } on ApiException catch (e) {
      if (e.isNotFound) {
        g.boteId = null;
        g.syncState = SyncState.failed;
        g.syncError = 'El bote ya no existe en el servidor (se reinició).';
      } else {
        g.vaultError = e.message;
      }
    } finally {
      g.vaultLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  static const contacts = ['Ana López', 'Luis Pérez', 'Sofía Ruiz', 'Marco Díaz', 'Valeria Gil', 'Diego Mora', 'Carolina Paz'];

  bool _solanaInitStarted = false;

  String _shortTx(String? sig) => sig == null ? '' : (sig.length > 12 ? '${sig.substring(0, 12)}…' : sig);

  void log(Group g, String t, IconData i, {ActivityType type = ActivityType.info, String? txSignature}) {
    feed.insert(0, Activity(g.name, t, i, groupId: g.id, type: type, txSignature: txSignature));
  }

  /// Inicializa listeners de wallet Solana e intenta reconexión automática silenciosa.
  Future<void> initSolana() async {
    if (_solanaInitStarted || _disposed) return;
    _solanaInitStarted = true;
    SolanaWeb.setBackendBase(api.baseUrl);

    SolanaWeb.registerEventListeners(
      onAccountChanged: (newPubkey) {
        if (_disposed || !walletConnected) return;
        if (newPubkey == null || newPubkey.isEmpty) {
          logout(skipBridgeDisconnect: true);
          return;
        }
        if (newPubkey != wallet) {
          wallet = newPubkey;
          explorerUrl = 'https://explorer.solana.com/address/$newPubkey?cluster=devnet';
          notifyListeners();
          refreshWalletBalance();
        }
      },
      onDisconnected: () {
        if (_disposed || !walletConnected) return;
        logout(skipBridgeDisconnect: true);
      },
    );

    final res = await SolanaWeb.autoConnect();
    if (_disposed || loggedIn) return;
    if (res['connected'] == true && res['publicKey'] != null) {
      final pubkey = res['publicKey'] as String;
      final provider = (res['provider'] as String?) ?? 'Phantom';
      final savedName = (res['savedName'] as String?) ?? '';
      loginWithWallet(pubkey, provider);
      await refreshWalletBalance();
      if (!_disposed && savedName.isNotEmpty && !onboarded) {
        finishProfile(savedName);
      }
    }
  }

  /// Consulta y sincroniza el balance SOL real de la wallet conectada.
  Future<void> refreshWalletBalance() async {
    if (_disposed || !walletConnected || wallet.isEmpty) return;
    final bal = await SolanaWeb.getBalance(wallet);
    if (!_disposed && walletConnected && bal['sol'] != null) {
      final solVal = (bal['sol'] as num).toDouble();
      // También intentar obtener balance USDC desde el vault info
      double usdcVal = usdcBalance;
      try {
        final vaultInfo = await SolanaWeb.getVaultInfo();
        if (vaultInfo['usdcMint'] is String) {
          final usdcBal = await SolanaWeb.getTokenBalance(wallet, vaultInfo['usdcMint'] as String);
          if (usdcBal['amount'] != null) {
            usdcVal = (usdcBal['amount'] as num).toDouble();
          }
        }
      } catch (_) {}
      updateBalances(sol: solVal, usdc: usdcVal);
    }
  }

  // ---------- auth ----------
  void login(String method, {String mail = ''}) {
    authMethod = method;
    email = mail.trim().isEmpty ? 'alex@splityield.app' : mail.trim();
    wallet = List.generate(44, (_) => '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'[_rnd.nextInt(58)]).join();
    loggedIn = true;
    notifyListeners();
  }

  /// Login con wallet Solana real (Phantom/Solflare).
  void loginWithWallet(String pubkey, String provider) {
    authMethod = provider;
    email = '';
    wallet = pubkey;
    walletConnected = true;
    walletProvider = provider;
    explorerUrl = 'https://explorer.solana.com/address/$pubkey?cluster=devnet';
    loggedIn = true;
    notifyListeners();
  }

  /// Actualiza los balances de SOL (y opcionalmente USDC) desde la blockchain.
  void updateBalances({double? sol, double? usdc}) {
    if (sol != null) solBalance = sol;
    if (usdc != null) usdcBalance = usdc;
    if (walletConnected) balance = solBalance;
    notifyListeners();
  }

  /// Simular airdrop para pruebas cuando el faucet no funciona.
  void simulateAirdrop(double sol) {
    solBalance += sol;
    if (walletConnected) balance = solBalance;
    notifyListeners();
  }

  /// Desconectar wallet y cerrar sesión limpia.
  Future<void> disconnectWallet() async {
    await logout();
  }

  void finishProfile(String n) {
    final fallback = email.contains('@') && !email.startsWith('alex@') ? email.split('@').first : 'Alex';
    name = n.trim().isEmpty ? fallback : n.trim();

    if (walletConnected) {
      balance = solBalance;
      SolanaWeb.saveProfileName(name);
    } else {
      balance = 250;
      _seed();
    }
    onboarded = true;
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  /// Acceso directo en 1 clic para evaluar la demo sin registro previo.
  void enterDemo() {
    login('Demo rápida', mail: 'alex@splityield.app');
    finishProfile('Alex Rivera');
  }

  void updateProfile(String n) {
    if (n.trim().isNotEmpty) {
      name = n.trim();
      if (walletConnected) SolanaWeb.saveProfileName(name);
    }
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
    final wasWalletConnected = walletConnected;
    _ticker?.cancel();
    _ticker = null;
    for (final t in _pendingTimers) {
      t.cancel();
    }
    _pendingTimers.clear();
    loggedIn = onboarded = false;
    authMethod = '';
    email = '';
    name = '';
    wallet = '';
    balance = 0;
    walletConnected = false;
    walletProvider = null;
    solBalance = 0;
    usdcBalance = 0;
    explorerUrl = null;
    _seq = 0;
    notifDeposits = notifVotes = faceIdPay = true;
    groups.clear();
    feed.clear();
    notifyListeners();
    if (wasWalletConnected && !skipBridgeDisconnect) {
      await SolanaWeb.disconnect();
    }
  }

  // 1 segundo real = 1 hora de rendimiento, para que se vea moverse en la demo.
  void _tick() {
    if (_disposed || groups.isEmpty) return;
    var changed = false;
    for (final g in groups) {
      if (g.settled == null && g.vault > 0) {
        g.yieldEarned += g.vault * g.apy / 365 / 24;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void fastForward(Group g, int days) {
    if (g.settled != null) return;
    g.yieldEarned += g.vault * g.apy / 365 * days;
    log(g, 'Simulaste +$days días: el bote generó más rendimiento', Icons.fast_forward, type: ActivityType.yield);
    notifyListeners();
  }

  void setProtocol(Group g, String protocol) {
    if (g.settled != null || g.protocol == protocol) return;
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
    syncGroupToBackend(g); // best-effort; la UI muestra el estado en el grupo
    return g;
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
    if (g.settled != null) return;
    var n = 0;
    for (final m in g.members.where((m) => m.id != me && m.status == MStatus.invited)) {
      m.status = MStatus.paid;
      n++;
    }
    if (n > 0) log(g, '$n amigos aportaron su cuota al bote', Icons.groups, type: ActivityType.deposit);
    notifyListeners();
  }

  void inviteMore(Group g, List<String> people) {
    if (g.settled != null || people.isEmpty) return;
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

  // ---------- votos ----------
  Poll createPoll(Group g, String q, List<String> opts) {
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
    notifyListeners();
  }

  void closePoll(Group g, Poll p) {
    if (p.closed || g.settled != null) return;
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

  void approveExpenseDemo(Group g, Expense e) {
    if (g.settled != null || e.status != EStatus.pending) return;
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
        if (walletConnected) {
          log(g, 'Reembolso aprobado: ${usd(e.amount)} a $payerName por ${e.desc}', Icons.bolt, type: ActivityType.expense);
          if (e.payerId == me && wallet.isNotEmpty) {
            _disburseExpenseOnChain(g, e);
          }
        } else {
          if (e.payerId == me) balance += e.amount;
          log(g, 'Reembolsados ${usd(e.amount)} a $payerName por ${e.desc}', Icons.bolt, type: ActivityType.expense);
        }
      }
    }
    notifyListeners();
  }

  Future<void> _disburseExpenseOnChain(Group g, Expense e) async {
    if (wallet.isEmpty) return;

    try {
      Map<String, dynamic> res;
      String amountLabel;

      if (g.currency == 'USDC') {
        // Reembolso directo en USDC via ApiClient (1:1 con el monto en dólares)
        res = await api.vaultRefundUSDC(wallet, e.amount, reason: 'Gasto: ${e.desc} (${g.name})');
        amountLabel = '${e.amount.toStringAsFixed(2)} USDC';
      } else {
        // Reembolso en SOL via ApiClient (conversión demo: USDC × 0.005)
        final solAmount = e.amount * 0.005;
        if (solAmount <= 0) return;
        res = await api.vaultRefundSOL(wallet, solAmount, reason: 'Gasto: ${e.desc} (${g.name})');
        amountLabel = '${solAmount.toStringAsFixed(4)} SOL';
      }

      if (_disposed || !walletConnected || !loggedIn) return;
      if (res['success'] == true) {
        final sig = res['signature'] as String?;
        e.txSignature = sig;
        log(
          g,
          'Reembolso on-chain: $amountLabel por ${e.desc} · TX: ${_shortTx(sig)}',
          Icons.bolt,
          type: ActivityType.expense,
          txSignature: sig,
        );
        await refreshWalletBalance();
      } else {
        log(
          g,
          'Reembolso en app (${e.desc}), sin TX on-chain: ${res['error'] ?? 'vault sin fondos'}',
          Icons.warning_amber_rounded,
          type: ActivityType.expense,
        );
        notifyListeners();
      }
    } on ApiException catch (err) {
      if (_disposed) return;
      log(
        g,
        'Reembolso en app (${e.desc}), sin TX on-chain: ${err.message}',
        Icons.warning_amber_rounded,
        type: ActivityType.expense,
      );
      notifyListeners();
    }
  }

  // ---------- check-in y cierre ----------
  void openCheckIn(Group g) {
    if (g.settled != null) return;
    g.checkInOpen = true;
    log(g, 'Confirmación de asistencia habilitada', Icons.place, type: ActivityType.info);
    notifyListeners();
  }

  void checkIn(Group g, String uid) {
    if (g.settled != null) return;
    final m = g.maybeMember(uid);
    if (m != null && m.status == MStatus.paid) m.status = MStatus.attended;
    if (uid == me) log(g, 'Confirmaste tu asistencia al plan', Icons.check_circle, type: ActivityType.deposit);
    notifyListeners();
  }

  void checkInAll(Group g) {
    if (g.settled != null) return;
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
      if (!walletConnected && m.id == me) balance += g.quota * (1 - g.penalty);
    }
    final s = g.computeSettlement(projectPendingAsFlaked: true, txSignature: txSignature);
    g.settled = s;
    if (!walletConnected && g.maybeMember(me)?.status == MStatus.attended) balance += s.perAttendee;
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
