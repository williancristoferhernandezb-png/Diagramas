// Tests sin red: reglas de dinero del bote y primitivas de seguridad.  npm test
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('crypto');
const { Keypair } = require('@solana/web3.js');
const D = require('../src/domain');
const { Security, verifySolanaSignature, hashPassword, verifyPassword, groupCode } = require('../src/security');

const group = (members, extra = {}) => ({
  code: 'TEST01', quota: 100, penalty: 0.5, apy: 0.065, yieldEarned: 0, expenses: [], activity: [],
  checkInOpen: false, settled: null, createdAt: new Date().toISOString(), members: members.map(([userId, status]) => ({ userId, name: userId, status })), ...extra,
});

test('saldo del bote: aportes + retenciones + rendimiento − gastos', () => {
  const g = group([['a', 'paid'], ['b', 'paid'], ['c', 'flaked'], ['d', 'invited']], { yieldEarned: 3 });
  g.expenses.push({ status: 'paid', amount: 20 }, { status: 'pending', amount: 999 });
  const s = D.stats(g);
  assert.equal(s.committed, 2);
  assert.equal(s.penalties, 50);
  assert.equal(s.vault, 200 + 50 + 3 - 20);
  assert.equal(s.needed, 2); // mayoría simple de quienes aportaron
});

test('reparto: asistentes se llevan el bote y quien no llegó recupera su garantía', () => {
  const g = group([['a', 'attended'], ['b', 'paid'], ['c', 'flaked']], { checkInOpen: true, yieldEarned: 10 });
  const s = D.computeSettlement(g, { projectPendingAsFlaked: true });
  assert.equal(s.attendees, 1);
  assert.equal(s.flakers, 2);
  assert.equal(s.pool, 100 + 2 * 50 + 10);
  assert.equal(s.perAttendee, 210);
  assert.equal(s.flakerRefund, 50);
});

test('sin proyectar, los pagos pendientes de check-in cuentan como asistentes', () => {
  const g = group([['a', 'attended'], ['b', 'paid']], { checkInOpen: true });
  assert.equal(D.computeSettlement(g).attendees, 2);
});

test('gasto: se aprueba con quórum y se rechaza con mayoría en contra', () => {
  const g = group([['a', 'paid'], ['b', 'paid'], ['c', 'paid']]);
  const ok = { id: 'e1', desc: 'Pan', amount: 30, status: 'pending', yes: ['a', 'b'], no: [] };
  assert.equal(D.resolveExpense(g, ok), 'paid');
  const bad = { id: 'e2', desc: 'Yate', amount: 30, status: 'pending', yes: [], no: ['b', 'c'] };
  assert.equal(D.resolveExpense(g, bad), 'rejected');
  const tooBig = { id: 'e3', desc: 'Casa', amount: 10_000, status: 'pending', yes: ['a', 'b'], no: [] };
  assert.equal(D.resolveExpense(g, tooBig), null); // aprobado pero sin fondos: queda pendiente
});

test('rendimiento simulado: crece con el tiempo y se congela al cerrar', () => {
  const t0 = Date.parse('2026-01-01T00:00:00Z');
  const g = group([['a', 'paid']], { yieldAt: new Date(t0).toISOString() });
  D.accrue(g, t0 + 365 * 24 * 3600 * 1000);
  assert.ok(Math.abs(g.yieldEarned - 6.5) < 1e-9);
  g.settled = { at: 'x' };
  D.accrue(g, t0 + 2 * 365 * 24 * 3600 * 1000);
  assert.ok(Math.abs(g.yieldEarned - 6.5) < 1e-9);
});

test('la vista del cliente nunca expone la clave de la bóveda', () => {
  const g = group([['a', 'paid']], { vault: { address: 'V', secretEnc: 'v1:secreto', ready: true }, polls: [] });
  const v = JSON.stringify(D.view(g, 0.005));
  assert.ok(!v.includes('secreto') && !v.includes('secretEnc'));
});

test('tokens de sesión: válidos, alterados o vencidos', () => {
  const sec = new Security({ jwtSecret: 'a', encryptionSecret: 'b' });
  const t = sec.signToken({ sub: 'u1' });
  assert.equal(sec.verifyToken(t).sub, 'u1');
  assert.equal(sec.verifyToken(t.slice(0, -2) + 'xx'), null);
  assert.equal(new Security({ jwtSecret: 'otro', encryptionSecret: 'b' }).verifyToken(t), null);
  assert.equal(sec.verifyToken(sec.signToken({ sub: 'u1' }, -10)), null);
});

test('claves cifradas: ida y vuelta, y fallan con otra clave', () => {
  const sec = new Security({ jwtSecret: 'a', encryptionSecret: 'b' });
  const kp = sec.newKeypair();
  assert.equal(sec.keypairFrom(kp.secretEnc).publicKey.toBase58(), kp.publicKey);
  assert.throws(() => new Security({ jwtSecret: 'a', encryptionSecret: 'c' }).keypairFrom(kp.secretEnc));
});

test('firma de wallet: acepta la correcta y rechaza otra wallet o mensaje alterado', () => {
  const kp = Keypair.generate();
  const key = crypto.createPrivateKey({
    key: { kty: 'OKP', crv: 'Ed25519', d: Buffer.from(kp.secretKey.slice(0, 32)).toString('base64url'), x: Buffer.from(kp.secretKey.slice(32)).toString('base64url') },
    format: 'jwk',
  });
  const sig = crypto.sign(null, Buffer.from('hola'), key).toString('base64');
  assert.equal(verifySolanaSignature(kp.publicKey.toBase58(), 'hola', sig), true);
  assert.equal(verifySolanaSignature(kp.publicKey.toBase58(), 'hola!', sig), false);
  assert.equal(verifySolanaSignature(Keypair.generate().publicKey.toBase58(), 'hola', sig), false);
  assert.equal(verifySolanaSignature('no-es-direccion', 'hola', sig), false);
});

test('códigos de bote: 6 caracteres sin ambiguos', () => {
  for (let i = 0; i < 200; i++) assert.match(groupCode(), /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/);
});

test('contraseñas: hash con sal propia y verificación', () => {
  const a = hashPassword('secreta123');
  const b = hashPassword('secreta123');
  assert.notEqual(a, b); // misma contraseña, distinta sal
  assert.equal(verifyPassword('secreta123', a), true);
  assert.equal(verifyPassword('secreta124', a), false);
  assert.equal(verifyPassword('secreta123', 'basura'), false);
  assert.ok(!a.includes('secreta123'));
});

test('API auth: registro, duplicado, login erróneo, login correcto y sesión', async () => {
  const fs = require('fs');
  const os = require('os');
  const path = require('path');
  const express = require('express');
  const { Connection } = require('@solana/web3.js');
  const { mountApi } = require('../src/api');

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'pernil-api-test-'));
  const prevDev = process.env.AUTH_DEV_CODES;
  process.env.AUTH_DEV_CODES = '1';
  const app = express();
  app.use(express.json());
  const admin = Keypair.generate();
  const { ready } = mountApi(app, {
    connection: new Connection('http://127.0.0.1:0'),
    getAdmin: () => admin,
    getUsdcMint: () => null,
    log: () => {},
    baseDir: tmpDir,
  });
  await ready;
  const server = app.listen(0);
  try {
    const base = `http://127.0.0.1:${server.address().port}/api`;
    const cfg = await (await fetch(`${base}/auth/config`)).json();
    assert.equal(cfg.password, true);
    assert.equal(cfg.wallet, true);

    const reg = await fetch(`${base}/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Marta', email: 'marta@example.com', password: 'clave-segura-1' }),
    });
    assert.equal(reg.status, 201);
    const regBody = await reg.json();
    assert.ok(regBody.token);
    assert.equal(regBody.user.name, 'Marta');
    assert.equal(regBody.user.wallet.custodial, true);

    const dup = await fetch(`${base}/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Marta 2', email: 'MARTA@example.com', password: 'clave-segura-1' }),
    });
    assert.equal(dup.status, 409);

    const bad = await fetch(`${base}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'marta@example.com', password: 'incorrecta' }),
    });
    assert.equal(bad.status, 401);

    const ok = await fetch(`${base}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'marta@example.com', password: 'clave-segura-1' }),
    });
    assert.equal(ok.status, 200);
    const okBody = await ok.json();
    assert.equal(okBody.user.id, regBody.user.id);

    // Al verificar el correo con OTP, la contraseña no verificada previa se revoca.
    const otpStart = await (await fetch(`${base}/auth/email/start`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'marta@example.com' }),
    })).json();
    assert.ok(otpStart.devCode);
    const otpVer = await fetch(`${base}/auth/email/verify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'marta@example.com', code: otpStart.devCode }),
    });
    assert.equal(otpVer.status, 200);
    const oldMe = await fetch(`${base}/me`, { headers: { Authorization: `Bearer ${okBody.token}` } });
    assert.equal(oldMe.status, 401);
  } finally {
    if (prevDev === undefined) delete process.env.AUTH_DEV_CODES;
    else process.env.AUTH_DEV_CODES = prevDev;
    server.close();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
