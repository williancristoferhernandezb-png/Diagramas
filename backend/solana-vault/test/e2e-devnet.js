// Prueba de punta a punta contra Devnet: tres usuarios, cobros, cancelación, gasto, cierre y pagos.
const crypto = require('crypto');
const fs = require('fs');
const { Keypair, Transaction, Connection, clusterApiUrl, PublicKey, sendAndConfirmTransaction } = require('@solana/web3.js');
const { getAssociatedTokenAddressSync, getAccount, createTransferCheckedInstruction } = require('@solana/spl-token');

// Uso: levanta el backend con AUTH_DEV_CODES=1 y una wallet admin con SOL de Devnet, luego:
//   API_URL=http://127.0.0.1:3456 npm run test:devnet
const BASE = (process.env.API_URL || 'http://127.0.0.1:3456').replace(/\/$/, '') + '/api';
const conn = new Connection(clusterApiUrl('devnet'), 'confirmed');
const phase = process.argv[2] || 'main';
const statePath = require('os').tmpdir() + '/splityield-e2e-state.json';
let ok = 0;
const check = (cond, label) => { if (!cond) { console.error('FALLA:', label); process.exit(1); } ok++; console.log('  ✓', label); };

async function call(method, path, body, token) {
  const r = await fetch(BASE + path, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const data = await r.json().catch(() => ({}));
  return { status: r.status, data };
}
const okCall = async (...a) => { const r = await call(...a); if (r.status >= 300) { console.error(a[0], a[1], r.status, r.data); process.exit(1); } return r.data; };

function signMessage(kp, message) {
  const seed = kp.secretKey.slice(0, 32), pub = kp.secretKey.slice(32);
  const key = crypto.createPrivateKey({ key: { kty: 'OKP', crv: 'Ed25519', d: Buffer.from(seed).toString('base64url'), x: Buffer.from(pub).toString('base64url') }, format: 'jwk' });
  return crypto.sign(null, Buffer.from(message, 'utf-8'), key).toString('base64');
}
async function emailLogin(email, name) {
  const s = await okCall('POST', '/auth/email/start', { email });
  const v = await okCall('POST', '/auth/email/verify', { email, code: s.devCode });
  await okCall('PATCH', '/me', { name }, v.token);
  return v;
}
async function walletLogin(kp, name) {
  const address = kp.publicKey.toBase58();
  const n = await okCall('POST', '/auth/wallet/nonce', { address });
  const bad = await call('POST', '/auth/wallet/verify', { address, nonce: n.nonce, signature: signMessage(Keypair.generate(), n.message) });
  check(bad.status === 401, 'firma de otra wallet rechazada');
  const n2 = await okCall('POST', '/auth/wallet/nonce', { address });
  const v = await okCall('POST', '/auth/wallet/verify', { address, nonce: n2.nonce, signature: signMessage(kp, n2.message) });
  await okCall('PATCH', '/me', { name }, v.token);
  return v;
}
async function usdcOf(owner, mint) {
  try { return Number((await getAccount(conn, getAssociatedTokenAddressSync(new PublicKey(mint), new PublicKey(owner), true))).amount) / 1e6; } catch { return 0; }
}
const member = (g, id) => g.members.find((m) => m.userId === id);

async function main() {
  const cfg = await okCall('GET', '/auth/config');
  check(cfg.wallet && cfg.email, `config: wallet + correo (almacenamiento: ${cfg.storage})`);
  check((await call('GET', '/groups')).status === 401, 'sin sesión no hay acceso');
  check((await call('POST', '/auth/email/verify', { email: 'x@y.com', code: '000000' })).status === 401, 'código inválido rechazado');

  const A = await emailLogin('ana@example.com', 'Ana');
  const bKp = Keypair.generate();
  const B = await walletLogin(bKp, 'Beto');
  const C = await emailLogin('caro@example.com', 'Caro');
  check(A.user.wallet.custodial && !B.user.wallet.custodial, 'correo = wallet custodiada, wallet = propia');
  check((await emailLogin('ana@example.com', 'Ana')).user.id === A.user.id, 'mismo correo → misma cuenta');

  const mint = cfg.usdcMint;
  for (const [u, label] of [[A, 'A'], [B, 'B'], [C, 'C']]) {
    const f = await okCall('POST', '/me/faucet', { currency: 'USDC' }, u.token);
    check(!!f.signature, `faucet USDC para ${label}`);
  }
  check((await call('POST', '/me/faucet', { currency: 'USDC' }, A.token)).status === 429, 'faucet limitado por tiempo');
  await okCall('POST', '/me/faucet', { currency: 'SOL' }, B.token);

  const created = await okCall('POST', '/groups', { name: 'Cena e2e', kind: 'cena', quota: 10, penalty: 0.5, protocol: 'Lulo', date: new Date(Date.now() + 864e5).toISOString(), currency: 'USDC' }, A.token);
  const code = created.group.code;
  check(created.group.vault.ready, `bote ${code} con bóveda lista`);
  const pub = await okCall('GET', `/public/groups/${code}`);
  check(pub.name === 'Cena e2e' && pub.memberCount === 1, 'vista pública del enlace');
  check((await call('GET', `/groups/${code}`, null, B.token)).status === 403, 'no miembro no ve el bote');
  await okCall('POST', `/groups/${code}/join`, null, B.token);
  await okCall('POST', `/groups/${code}/join`, null, C.token);

  // A paga con saldo custodiado
  const dA = await okCall('POST', `/groups/${code}/deposit/custodial`, null, A.token);
  check(member(dA.group, A.user.id).status === 'paid', 'A aportó con saldo SplitYield');
  check((await call('POST', `/groups/${code}/deposit/custodial`, null, A.token)).status === 409, 'no se cobra dos veces');

  // B firma la transacción con su propia wallet
  const prep = await okCall('POST', `/groups/${code}/deposit/prepare`, null, B.token);
  const tx = Transaction.from(Buffer.from(prep.transaction, 'base64'));
  tx.partialSign(bKp);
  const sig = await conn.sendRawTransaction(tx.serialize());
  await conn.confirmTransaction(sig, 'confirmed');
  const cB = await okCall('POST', `/groups/${code}/deposit/confirm`, { reference: prep.reference, signature: sig }, B.token);
  check(cB.status === 'confirmed' && member(cB.group, B.user.id).status === 'paid', 'B aportó firmando con su wallet (verificado on-chain)');
  check((await call('POST', `/groups/${code}/deposit/confirm`, { reference: prep.reference, signature: sig }, A.token)).status === 404, 'otro usuario no puede usar ese cobro');

  // C paga y luego cancela → reembolso del 50 %
  await okCall('POST', `/groups/${code}/deposit/custodial`, null, C.token);
  const before = await usdcOf(C.user.wallet.address, mint);
  const can = await okCall('POST', `/groups/${code}/cancel`, {}, C.token);
  check(can.payout.status === 'confirmed' && member(can.group, C.user.id).status === 'flaked', 'C canceló y recibió su reembolso');
  check(Math.abs((await usdcOf(C.user.wallet.address, mint)) - before - 5) < 1e-6, 'reembolso on-chain exacto (5 USDC)');

  // Votación
  const pg = await okCall('POST', `/groups/${code}/polls`, { question: '¿Dónde?', options: ['Aquí', 'Allá'] }, B.token);
  const poll = pg.group.polls[0];
  await okCall('POST', `/groups/${code}/polls/${poll.id}/vote`, { option: 1 }, A.token);
  const closed = await okCall('POST', `/groups/${code}/polls/${poll.id}/close`, null, B.token);
  check(closed.group.polls[0].closed && closed.group.activity[0].text.includes('Allá'), 'votación creada, votada y cerrada');

  // Gasto de A aprobado por B → pago on-chain a A
  const ex = await okCall('POST', `/groups/${code}/expenses`, { desc: 'Pan', amount: 4, category: 'Comida' }, A.token);
  const expId = ex.group.expenses[0].id;
  check(ex.group.expenses[0].status === 'pending', 'gasto pendiente de quórum');
  const aBefore = await usdcOf(A.user.wallet.address, mint);
  const ev = await okCall('POST', `/groups/${code}/expenses/${expId}/vote`, { approve: true }, B.token);
  check(ev.payout?.status === 'confirmed' && ev.group.expenses[0].status === 'paid', 'gasto aprobado y reembolsado');
  check(Math.abs((await usdcOf(A.user.wallet.address, mint)) - aBefore - 4) < 1e-6, 'reembolso del gasto on-chain (4 USDC)');

  // Asistencia y cierre: A llega, B no
  check((await call('POST', `/groups/${code}/settle`, null, A.token)).status === 409, 'no cierra sin asistentes');
  check((await call('POST', `/groups/${code}/checkin/open`, null, B.token)).status === 403, 'solo el creador abre el check-in');
  await okCall('POST', `/groups/${code}/checkin/open`, null, A.token);
  await okCall('POST', `/groups/${code}/checkin`, {}, A.token);
  const aPre = await usdcOf(A.user.wallet.address, mint);
  const bPre = await usdcOf(B.user.wallet.address, mint);
  const st = await okCall('POST', `/groups/${code}/settle`, null, A.token);
  check(st.payouts.length === 2 && st.payouts.every((p) => p.status === 'confirmed'), 'cierre: 2 pagos confirmados');
  const aGot = (await usdcOf(A.user.wallet.address, mint)) - aPre;
  const bGot = (await usdcOf(B.user.wallet.address, mint)) - bPre;
  check(Math.abs(bGot - 5) < 1e-6, `B (no asistió) recupera 5 USDC (recibió ${bGot})`);
  check(aGot >= 16 && aGot < 16.05, `A (asistió) recibe ~16 USDC + rendimiento (recibió ${aGot})`);
  const left = await usdcOf(st.group.vault.address, mint);
  check(left >= 0 && left < 0.02, `la bóveda queda vacía (resto ${left})`);
  check((await call('POST', `/groups/${code}/settle`, null, A.token)).status === 409, 'no se puede cerrar dos veces');

  const act = await okCall('GET', '/me/activity', null, A.token);
  check(act.items.filter((i) => i.txSignature).length >= 4, `movimientos con TX (${act.items.length} en total)`);

  // Grupo 2: cobro por Solana Pay (QR) pagado "desde otra wallet" y confirmado sin firma
  const g2 = (await okCall('POST', '/groups', { name: 'Viaje e2e', kind: 'viaje', quota: 3, penalty: 0.2, protocol: 'Kamino', date: new Date(Date.now() + 864e5).toISOString(), currency: 'USDC' }, A.token)).group;
  await okCall('POST', `/groups/${g2.code}/join`, null, B.token);
  const link = await okCall('POST', `/groups/${g2.code}/deposit/link`, null, B.token);
  check(link.url.startsWith(`solana:${g2.vault.address}?amount=3.00&spl-token=${mint}&reference=`), 'URL de Solana Pay válida');
  const pending = await call('POST', `/groups/${g2.code}/deposit/confirm`, { reference: link.reference }, B.token);
  check(pending.status === 202, 'antes de pagar queda pendiente');
  // Pago "externo" siguiendo la URL: transferencia SPL con la reference
  const m = new PublicKey(mint), vault = new PublicKey(g2.vault.address);
  const ix = createTransferCheckedInstruction(getAssociatedTokenAddressSync(m, bKp.publicKey), m, getAssociatedTokenAddressSync(m, vault, true), bKp.publicKey, 3_000_000, 6);
  ix.keys.push({ pubkey: new PublicKey(link.reference), isSigner: false, isWritable: false });
  await sendAndConfirmTransaction(conn, new Transaction().add(ix), [bKp], { commitment: 'confirmed' });
  const conf = await okCall('POST', `/groups/${g2.code}/deposit/confirm`, { reference: link.reference }, B.token);
  check(conf.status === 'confirmed' && member(conf.group, B.user.id).status === 'paid', 'cobro Solana Pay encontrado por reference y confirmado');

  fs.writeFileSync(statePath, JSON.stringify({ A, code, g2: g2.code }));
  console.log(`\nOK: ${ok} comprobaciones`);
}

async function afterRestart() {
  const s = JSON.parse(fs.readFileSync(statePath));
  const gs = await okCall('GET', '/groups', null, s.A.token);
  check(gs.groups.some((g) => g.code === s.code && g.settled) && gs.groups.some((g) => g.code === s.g2), 'tras reiniciar: sesión y botes siguen en Postgres');
  console.log(`\nOK: ${ok} comprobaciones`);
}

(phase === 'restart' ? afterRestart() : main()).catch((e) => { console.error(e); process.exit(1); });
