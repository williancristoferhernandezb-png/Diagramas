// Reglas de negocio de un bote. Funciones puras sobre el documento del grupo:
// son el mismo cálculo que hace el cliente (frontend/lib/store.dart), pero aquí deciden el dinero.

const YEAR_MS = 365 * 24 * 60 * 60 * 1000;
const APY = { Lulo: 0.065, Kamino: 0.078 };
const KINDS = ['viaje', 'cena', 'cumple', 'casa', 'fiesta', 'escapada'];
const CATEGORIES = ['Alojamiento', 'Comida', 'Transporte', 'Actividad', 'Otro'];

const by = (g, status) => g.members.filter((m) => m.status === status);
const member = (g, userId) => g.members.find((m) => m.userId === userId) || null;
const isContributor = (m) => !!m && (m.status === 'paid' || m.status === 'attended');
const round2 = (n) => Math.round(n * 100) / 100;

function stats(g) {
  const committed = by(g, 'paid').length + by(g, 'attended').length;
  const deposits = committed * g.quota;
  const penalties = by(g, 'flaked').length * g.quota * g.penalty;
  const spent = g.expenses.filter((e) => e.status === 'paid').reduce((a, e) => a + e.amount, 0);
  const vault = Math.max(0, deposits + penalties + g.yieldEarned - spent);
  return { committed, deposits, penalties, spent, vault, needed: Math.max(1, Math.floor(committed / 2) + 1) };
}

/** Rendimiento simulado en tiempo real (la estrategia DeFi no existe en devnet). */
function accrue(g, now = Date.now()) {
  if (g.settled) return;
  const last = Date.parse(g.yieldAt || g.createdAt);
  const dt = Math.max(0, now - last);
  const { vault } = stats(g);
  if (vault > 0 && dt > 0) g.yieldEarned += (vault * g.apy * dt) / YEAR_MS;
  g.yieldAt = new Date(now).toISOString();
}

/** Reparto final (mismo algoritmo que Group.computeSettlement en el cliente). */
function computeSettlement(g, { projectPendingAsFlaked = false } = {}) {
  const pendingCheckIns = by(g, 'paid').length;
  const attended = by(g, 'attended').length;
  const alreadyFlaked = by(g, 'flaked').length;
  const treatPaidAsFlaked = !!g.settled || (g.checkInOpen && projectPendingAsFlaked);
  const attendees = treatPaidAsFlaked ? attended : attended + pendingCheckIns;
  const flakers = treatPaidAsFlaked ? alreadyFlaked + pendingCheckIns : alreadyFlaked;
  const { spent } = stats(g);
  const deposits = attendees * g.quota;
  const penalties = flakers * g.quota * g.penalty;
  const pool = Math.max(0, deposits + penalties + g.yieldEarned - spent);
  const perAttendee = attendees === 0 ? 0 : pool / attendees;
  return {
    deposits, penalties, yieldEarned: g.yieldEarned, spent, pool, perAttendee,
    flakerRefund: g.quota * (1 - g.penalty), attendees, flakers, pendingCheckIns,
  };
}

function addActivity(g, { text, type = 'info', actorId = null, txSignature = null }) {
  g.activity.unshift({ id: `a_${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`, at: new Date().toISOString(), text, type, actorId, txSignature });
  if (g.activity.length > 300) g.activity.length = 300;
}

/** Aplica votos de un gasto. Devuelve 'paid' si quedó aprobado (hay que pagarlo), 'rejected', o null. */
function resolveExpense(g, e) {
  if (e.status !== 'pending') return null;
  const { needed, vault } = stats(g);
  if (e.no.length >= needed) {
    e.status = 'rejected';
    addActivity(g, { text: `Gasto rechazado: ${e.desc}`, type: 'expense' });
    return 'rejected';
  }
  if (e.yes.length >= needed) {
    if (vault < e.amount) {
      addActivity(g, { text: `Aprobado, pero faltan ${(e.amount - vault).toFixed(2)} USD en el bote para ${e.desc}`, type: 'expense' });
      return null;
    }
    e.status = 'paid';
    return 'paid';
  }
  return null;
}

/** Vista que recibe el cliente: sin claves y con datos derivados listos para pintar. */
function view(g, solPerUsd) {
  const s = stats(g);
  return {
    code: g.code, name: g.name, kind: g.kind, quota: g.quota, penalty: g.penalty, protocol: g.protocol, apy: g.apy,
    currency: g.currency, date: g.date, createdAt: g.createdAt, creatorId: g.creatorId,
    vault: { address: g.vault.address, ready: !!g.vault.ready },
    members: g.members.map(({ userId, name, status, joinedAt, depositSig }) => ({ userId, name, status, joinedAt, depositSig: depositSig || null })),
    polls: g.polls, expenses: g.expenses, checkInOpen: g.checkInOpen,
    yieldEarned: g.yieldEarned, yieldAt: g.yieldAt, yieldPerSecond: g.settled ? 0 : (s.vault * g.apy) / (YEAR_MS / 1000),
    settled: g.settled, activity: g.activity.slice(0, 80), solPerUsd,
  };
}

function publicView(g, creatorName) {
  return {
    code: g.code, name: g.name, kind: g.kind, quota: g.quota, penalty: g.penalty, protocol: g.protocol, apy: g.apy,
    currency: g.currency, date: g.date, creatorName, memberCount: g.members.length,
    paidCount: g.members.filter(isContributor).length, settled: !!g.settled,
  };
}

module.exports = {
  APY, KINDS, CATEGORIES, by, member, isContributor, stats, accrue, computeSettlement, addActivity, resolveExpense, view, publicView, round2,
};
