// API de Pernil: autenticación, botes compartidos, cobros on-chain y movimientos.
// El servidor es la fuente de verdad: calcula y ejecuta todo movimiento de dinero.

const path = require('path');
const express = require('express');
const { Keypair, PublicKey } = require('@solana/web3.js');
const { Store } = require('./store');
const { Security, verifySolanaSignature, hashPassword, verifyPassword, randomId, groupCode, otpCode } = require('./security');
const { Chain } = require('./chain');
const D = require('./domain');

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
const fail = (status, message) => { throw new HttpError(status, message); };

function friendlyChainError(e) {
  const m = String(e?.message || e);
  if (/insufficient (funds|lamports)|0x1\b|Saldo SOL insuficiente/i.test(m)) return 'Fondos insuficientes en la cuenta de origen';
  if (/blockhash|timeout|timed out|fetch failed|ECONN|503|429/i.test(m)) return 'La red de Solana no respondió. Reintentando automáticamente.';
  return m.length > 160 ? `${m.slice(0, 160)}…` : m;
}

function mountApi(app, { connection, getAdmin, getUsdcMint, log, baseDir }) {
  const env = process.env;
  const isProd = !!env.RENDER || env.NODE_ENV === 'production';
  const adminSecretSeed = () => {
    const a = getAdmin();
    return a ? Buffer.from(a.secretKey).toString('hex') : 'dev-only';
  };
  const jwtSecret = env.JWT_SECRET || adminSecretSeed();
  if (!env.JWT_SECRET) log('warn', 'JWT_SECRET no definido: se deriva de la wallet del servidor. Defínelo en producción.');

  const cfg = {
    googleClientId: (env.GOOGLE_CLIENT_ID || '').trim(),
    resendKey: (env.RESEND_API_KEY || '').trim(),
    emailFrom: env.EMAIL_FROM || 'Pernil <onboarding@resend.dev>',
    devCodes: env.AUTH_DEV_CODES === '1',
    solPerUsd: Number(env.SOL_PER_USD || 0.005),
    faucetUsdc: Number(env.FAUCET_USDC || 500),
    faucetSol: Number(env.FAUCET_SOL || 0.25),
  };

  const store = new Store({ databaseUrl: env.DATABASE_URL, filePath: path.join(baseDir, '.pernil-data.json'), log });
  // La clave de cifrado de bóvedas y wallets custodiadas NO depende de JWT_SECRET: rotar las sesiones
  // no debe dejar las claves guardadas indescifrables. Cambiar ENCRYPTION_SECRET o la wallet admin sí lo haría.
  const sec = new Security({ jwtSecret, encryptionSecret: env.ENCRYPTION_SECRET || adminSecretSeed() });
  const chain = new Chain({ connection, getAdmin, getUsdcMint, solPerUsd: cfg.solPerUsd, log });
  const router = express.Router();

  // ── Utilidades ──────────────────────────────────────────────
  const h = (fn) => async (req, res) => {
    try {
      await fn(req, res);
    } catch (e) {
      if (e instanceof HttpError) return res.status(e.status).json({ error: e.message });
      log('err', `${req.method} ${req.path}: ${e.stack || e.message}`);
      res.status(500).json({ error: friendlyChainError(e) });
    }
  };

  const locks = new Map();
  // Serializa las operaciones de un mismo bote. La cola interna nunca queda rechazada.
  function withLock(key, fn) {
    const prev = locks.get(key) || Promise.resolve();
    const next = prev.then(fn);
    const tail = next.catch(() => {});
    locks.set(key, tail);
    tail.then(() => { if (locks.get(key) === tail) locks.delete(key); });
    return next;
  }

  const buckets = new Map();
  function rateLimit(key, max, windowMs) {
    const now = Date.now();
    const b = buckets.get(key) || { n: 0, reset: now + windowMs };
    if (now > b.reset) { b.n = 0; b.reset = now + windowMs; }
    b.n++;
    buckets.set(key, b);
    if (b.n > max) fail(429, 'Demasiados intentos. Espera un momento y vuelve a intentar.');
  }
  const ip = (req) => (req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').toString().split(',')[0].trim();

  const str = (v, max, field) => {
    const s = typeof v === 'string' ? v.trim() : '';
    if (!s || s.length > max) fail(400, `${field} inválido`);
    return s;
  };
  const num = (v, min, maxv, field) => {
    const n = Number(v);
    if (!Number.isFinite(n) || n < min || n > maxv) fail(400, `${field} fuera de rango`);
    return n;
  };

  // ── Usuarios ────────────────────────────────────────────────
  const idx = (key) => store.get('idx', key)?.userId || null;
  const setIdx = (key, userId) => store.save('idx', key, { userId });

  async function createUser({ name = '', email = null, googleSub = null, walletAddress = null, provider }) {
    const id = randomId('u_');
    let wallet;
    if (walletAddress) wallet = { address: walletAddress, custodial: false };
    else {
      const kp = sec.newKeypair();
      wallet = { address: kp.publicKey, custodial: true, secretEnc: kp.secretEnc };
    }
    const u = { id, name, email, googleSub, wallet, provider, providers: [provider], createdAt: new Date().toISOString() };
    await store.save('users', id, u);
    if (email) await setIdx(`email:${email}`, id);
    if (googleSub) await setIdx(`google:${googleSub}`, id);
    if (walletAddress) await setIdx(`wallet:${walletAddress}`, id);
    log('info', `Usuario nuevo ${id} vía ${provider}`);
    return u;
  }

  /**
   * Quien acaba de demostrar que es dueño del correo (Google o código) entra a una cuenta existente.
   * Si esa cuenta se registró con contraseña sin verificar, la contraseña se anula y se cierran sus
   * sesiones: así nadie puede pre-registrar un correo ajeno y quedarse con acceso a la cuenta.
   */
  async function claimVerifiedEmail(user) {
    if (user.emailVerified) return;
    user.emailVerified = true;
    if (user.passwordHash) {
      delete user.passwordHash;
      user.sessionVersion = (user.sessionVersion || 0) + 1;
      log('warn', `Cuenta ${user.id}: contraseña sin verificar anulada al verificar el correo`);
    }
    await store.save('users', user.id, user);
  }

  const publicUser = (u) => ({
    id: u.id, name: u.name, email: u.email, provider: u.provider, providers: u.providers,
    wallet: { address: u.wallet.address, custodial: !!u.wallet.custodial }, createdAt: u.createdAt,
  });

  // sv (versión de sesión): al subirla se invalidan todos los tokens anteriores de esa cuenta.
  function session(u, isNew = false) {
    return { token: sec.signToken({ sub: u.id, sv: u.sessionVersion || 0 }), user: publicUser(u), isNew };
  }

  function auth(req, res, next) {
    const m = /^Bearer (.+)$/.exec(req.headers.authorization || '');
    const payload = m && sec.verifyToken(m[1]);
    const found = payload && store.get('users', payload.sub);
    const user = found && (payload.sv || 0) === (found.sessionVersion || 0) ? found : null;
    if (!user) return res.status(401).json({ error: 'Tu sesión expiró. Vuelve a iniciar sesión.', code: 'SESSION_EXPIRED' });
    req.user = user;
    next();
  }
  const authed = (fn) => [auth, h(fn)];

  function userActivity(userId, entry) {
    const doc = store.get('useract', userId) || { items: [] };
    doc.items.unshift({ id: randomId('a_'), at: new Date().toISOString(), ...entry });
    doc.items.length = Math.min(doc.items.length, 100);
    return store.save('useract', userId, doc);
  }

  // ── Grupos ──────────────────────────────────────────────────
  const getGroup = (code) => store.get('groups', String(code || '').toUpperCase());
  const saveGroup = (g) => store.save('groups', g.code, g);
  const vaultKeypair = (g) => sec.keypairFrom(g.vault.secretEnc);

  function requireGroup(code, user, { memberOnly = true } = {}) {
    const g = getGroup(code);
    if (!g) fail(404, 'Ese bote no existe');
    D.accrue(g);
    if (memberOnly && !D.member(g, user.id)) fail(403, 'No eres parte de este bote');
    return g;
  }
  const requireCreator = (g, user) => { if (g.creatorId !== user.id) fail(403, 'Solo quien creó el bote puede hacer esto'); };
  const requireOpen = (g) => { if (g.settled) fail(409, 'Este bote ya fue cerrado'); };
  const groupView = (g) => D.view(g, cfg.solPerUsd);

  async function ensureVaultReady(g) {
    if (g.vault.ready) return;
    if (g.vault.mode === 'program') {
      const creator = store.get('users', g.creatorId);
      await chain.ensureProgramPot({
        code: g.code,
        creator: creator?.wallet?.address || chain.admin.publicKey.toBase58(),
        amountUsd: g.quota,
        penalty: g.penalty,
        currency: g.currency,
      });
    } else {
      await chain.ensureVault(g.vault.address, g.currency);
    }
    g.vault.ready = true;
    await saveGroup(g);
  }

  // ── Pagos desde la bóveda (idempotentes, con reintento) ─────
  // 1) queuePayout registra el pago ANTES de tocar el estado, así un reinicio no lo pierde.
  // 2) execPayout lo envía; si ya se intentó, busca la reference en la red antes de reenviar.
  const floorCents = (n) => Math.floor(n * 100 + 1e-6) / 100;

  async function queuePayout(g, { id, toUserId, amountUsd, reason, label }) {
    const existing = store.get('payouts', id);
    if (existing) return existing;
    const to = store.get('users', toUserId);
    if (!to) return null;
    const p = {
      id, code: g.code, toUserId, toAddress: to.wallet.address, amountUsd: floorCents(amountUsd), currency: g.currency, reason, label,
      reference: Keypair.generate().publicKey.toBase58(), status: 'pending', attempts: 0, createdAt: new Date().toISOString(),
    };
    await store.save('payouts', id, p);
    return p;
  }

  async function execPayout(g, id) {
    const p = store.get('payouts', id);
    if (!p || p.status === 'confirmed') return p;
    if (p.amountUsd <= 0) {
      p.status = 'confirmed';
      await store.save('payouts', id, p);
      return p;
    }
    if (p.attempts > 0) {
      const found = await chain.findReference(p.reference).catch(() => null);
      if (found) return markPaid(g, p, found);
    }
    p.attempts++;
    p.lastAttemptAt = new Date().toISOString();
    await store.save('payouts', id, p);
    try {
      let sig;
      if (g.vault.mode === 'program') {
        if (p.id.startsWith('cancel:')) {
          sig = await chain.cancelAndRefundProgram({ code: g.code, memberAddress: p.toAddress, currency: p.currency, reference: p.reference });
        } else if (p.id.startsWith('settle:')) {
          sig = await chain.settleMemberProgram({ code: g.code, memberAddress: p.toAddress, amountUsd: p.amountUsd, currency: p.currency, reference: p.reference });
        } else {
          sig = await chain.payExpenseProgram({ code: g.code, recipientAddress: p.toAddress, amountUsd: p.amountUsd, currency: p.currency, reference: p.reference });
        }
      } else {
        sig = await chain.transferFrom({ fromKeypair: vaultKeypair(g), to: p.toAddress, amountUsd: p.amountUsd, currency: p.currency, reference: p.reference });
      }
      return markPaid(g, p, sig);
    } catch (e) {
      p.status = 'failed';
      p.error = friendlyChainError(e);
      await store.save('payouts', id, p);
      log('warn', `Pago ${id} falló (intento ${p.attempts}): ${e.message}`);
      return p;
    }
  }

  async function markPaid(g, p, signature) {
    p.status = 'confirmed';
    p.signature = signature;
    p.confirmedAt = new Date().toISOString();
    delete p.error;
    await store.save('payouts', p.id, p);
    const to = store.get('users', p.toUserId);
    D.addActivity(g, { text: `${p.label}: ${chain.displayAmount(p.amountUsd, p.currency)} a ${to?.name || 'integrante'}`, type: p.reason, actorId: p.toUserId, txSignature: signature });
    await saveGroup(g);
    return p;
  }

  const payoutView = (p) => p && { id: p.id, status: p.status, signature: p.signature || null, error: p.error || null, amountUsd: p.amountUsd };

  // ── Depósitos ───────────────────────────────────────────────
  async function newDeposit(g, user, method) {
    const reference = Keypair.generate().publicKey.toBase58();
    const dep = { reference, code: g.code, userId: user.id, amountUsd: g.quota, currency: g.currency, method, status: 'pending', createdAt: new Date().toISOString() };
    await store.save('deposits', reference, dep);
    return dep;
  }

  const confirmDeposit = (dep, signature) => withLock(dep.code, () => confirmDepositInner(dep, signature));

  async function confirmDepositInner(dep, signature) {
    {
      dep = store.get('deposits', dep.reference);
      if (dep.status === 'confirmed') return { ok: true, already: true };
      const g = getGroup(dep.code);
      const check = await chain.verifyDeposit({ signature, vault: g.vault.address, amountUsd: dep.amountUsd, currency: dep.currency, reference: dep.reference });
      if (!check.ok) return check;
      dep.status = 'confirmed';
      dep.signature = signature;
      dep.confirmedAt = new Date().toISOString();
      await store.save('deposits', dep.reference, dep);
      D.accrue(g);
      const m = D.member(g, dep.userId);
      const amount = chain.displayAmount(dep.amountUsd, dep.currency);
      if (m && m.status === 'invited' && !g.settled) {
        if (g.vault.mode === 'program' && dep.method === 'solana-pay') {
          const u = store.get('users', dep.userId);
          if (u?.wallet?.address) {
            await chain.recordExternalDeposit({ code: g.code, memberAddress: u.wallet.address, currency: g.currency })
              .catch((e) => log('warn', `RecordExternalDeposit ${g.code}: ${e.message}`));
          }
        }
        m.status = 'paid';
        m.depositSig = signature;
        D.addActivity(g, { text: `${m.name} aportó su cuota (${amount})`, type: 'deposit', actorId: dep.userId, txSignature: signature });
        await saveGroup(g);
        await userActivity(dep.userId, { text: `Aportaste ${amount} a ${g.name}`, type: 'deposit', groupCode: g.code, groupName: g.name, txSignature: signature });
        return { ok: true };
      }
      // Pago repetido o bote cerrado: se devuelve automáticamente.
      D.addActivity(g, { text: `Se recibió un pago extra de ${m?.name || 'un integrante'}; se devolverá`, type: 'deposit', txSignature: signature });
      const queued = await queuePayout(g, { id: `dup:${dep.reference}`, toUserId: dep.userId, amountUsd: dep.amountUsd, reason: 'deposit', label: 'Devolución de pago extra' });
      await saveGroup(g);
      const p = queued && (await execPayout(g, queued.id));
      return { ok: true, refunded: payoutView(p) };
    }
  }

  // ════════════════════════════════════════════════════════════
  //  Rutas
  // ════════════════════════════════════════════════════════════

  router.get('/auth/config', (_req, res) => {
    res.json({
      wallet: true,
      google: cfg.googleClientId || null,
      email: !!cfg.resendKey || cfg.devCodes, // código por correo (Resend)
      password: true, // registro e inicio con correo y contraseña
      network: 'devnet',
      programId: chain.programId.toBase58(),
      solPerUsd: cfg.solPerUsd,
      usdcMint: getUsdcMint()?.toBase58() || null,
      storage: store.backend,
    });
  });

  // ── Correo y contraseña: registro e inicio de sesión sin servicios externos ──
  const emailOf = (v) => {
    const email = str(v, 254, 'Correo').toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) fail(400, 'Correo inválido');
    return email;
  };
  const passwordOf = (v) => {
    const pw = typeof v === 'string' ? v : '';
    if (pw.length < 8) fail(400, 'La contraseña debe tener al menos 8 caracteres');
    if (pw.length > 200) fail(400, 'La contraseña es demasiado larga');
    return pw;
  };

  router.post('/auth/register', h(async (req, res) => {
    rateLimit(`register:${ip(req)}`, 10, 60 * 60_000);
    const email = emailOf(req.body?.email);
    const password = passwordOf(req.body?.password);
    const name = str(req.body?.name, 40, 'Nombre');
    if (idx(`email:${email}`)) fail(409, 'Ya existe una cuenta con ese correo. Inicia sesión.');
    const user = await createUser({ email, name, provider: 'password' });
    user.passwordHash = hashPassword(password);
    await store.save('users', user.id, user);
    res.status(201).json(session(user, true));
  }));

  router.post('/auth/login', h(async (req, res) => {
    const email = emailOf(req.body?.email);
    rateLimit(`login:${email}`, 10, 15 * 60_000);
    rateLimit(`loginip:${ip(req)}`, 30, 15 * 60_000);
    const password = typeof req.body?.password === 'string' ? req.body.password : '';
    const userId = idx(`email:${email}`);
    const user = userId ? store.get('users', userId) : null;
    // Mismo mensaje y mismo costo si el correo no existe: no se revela qué cuentas hay.
    const ok = verifyPassword(password, user?.passwordHash || 'scrypt$16384$8$1$AAAAAAAAAAAAAAAAAAAAAA$' + 'A'.repeat(86));
    if (!user || !user.passwordHash || !ok) fail(401, 'Correo o contraseña incorrectos. Si creaste la cuenta con Google, con código o con wallet, entra por ese método.');
    res.json(session(user, false));
  }));

  // Wallet: firma de un mensaje con nonce (Sign-In With Solana).
  const nonces = new Map();
  router.post('/auth/wallet/nonce', h(async (req, res) => {
    rateLimit(`nonce:${ip(req)}`, 30, 60_000);
    const address = str(req.body?.address, 64, 'Dirección');
    try { new PublicKey(address); } catch (_) { fail(400, 'Dirección Solana inválida'); }
    const nonce = randomId();
    const message = `Pernil quiere que inicies sesión con tu cuenta de Solana:\n${address}\n\nEsta firma no mueve fondos ni cuesta comisión.\n\nNonce: ${nonce}\nEmitido: ${new Date().toISOString()}`;
    nonces.set(nonce, { address, message, exp: Date.now() + 5 * 60_000 });
    res.json({ nonce, message });
  }));

  router.post('/auth/wallet/verify', h(async (req, res) => {
    rateLimit(`wverify:${ip(req)}`, 30, 60_000);
    const { address, nonce, signature } = req.body || {};
    const n = nonces.get(nonce);
    nonces.delete(nonce);
    if (!n || n.exp < Date.now() || n.address !== address) fail(401, 'La solicitud de firma expiró. Vuelve a intentarlo.');
    if (!verifySolanaSignature(address, n.message, String(signature || ''))) fail(401, 'La firma no es válida');
    const existing = idx(`wallet:${address}`);
    const user = existing ? store.get('users', existing) : await createUser({ walletAddress: address, provider: 'wallet' });
    res.json(session(user, !existing));
  }));

  // Google: el cliente obtiene un access token con Google Identity Services y aquí se valida.
  router.post('/auth/google', h(async (req, res) => {
    if (!cfg.googleClientId) fail(503, 'El inicio con Google no está configurado en el servidor');
    rateLimit(`google:${ip(req)}`, 20, 60_000);
    const token = str(req.body?.accessToken, 4096, 'Token');
    const infoRes = await fetch(`https://oauth2.googleapis.com/tokeninfo?access_token=${encodeURIComponent(token)}`);
    const info = await infoRes.json().catch(() => ({}));
    if (!infoRes.ok || (info.aud !== cfg.googleClientId && info.azp !== cfg.googleClientId)) fail(401, 'No se pudo validar tu cuenta de Google');
    if (!info.sub || !info.email || (info.email_verified !== 'true' && info.email_verified !== true)) fail(401, 'Tu correo de Google no está verificado');
    const profileRes = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', { headers: { Authorization: `Bearer ${token}` } });
    const profile = profileRes.ok ? await profileRes.json() : {};
    const email = String(info.email).toLowerCase();
    let userId = idx(`google:${info.sub}`) || idx(`email:${email}`);
    let isNew = false;
    let user;
    if (userId) {
      user = store.get('users', userId);
      await claimVerifiedEmail(user);
      if (!user.googleSub) {
        user.googleSub = info.sub;
        user.providers = [...new Set([...(user.providers || []), 'google'])];
        await store.save('users', user.id, user);
        await setIdx(`google:${info.sub}`, user.id);
      }
    } else {
      user = await createUser({ name: profile.given_name || profile.name || '', email, googleSub: info.sub, provider: 'google' });
      user.emailVerified = true;
      await store.save('users', user.id, user);
      isNew = true;
    }
    res.json(session(user, isNew));
  }));

  // Correo: código de 6 dígitos (Resend en producción; AUTH_DEV_CODES=1 lo devuelve para pruebas).
  const otps = new Map();
  router.post('/auth/email/start', h(async (req, res) => {
    if (!cfg.resendKey && !cfg.devCodes) fail(503, 'El inicio con correo no está configurado en el servidor');
    const email = str(req.body?.email, 254, 'Correo').toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) fail(400, 'Correo inválido');
    rateLimit(`otp:${email}`, 5, 15 * 60_000);
    rateLimit(`otpip:${ip(req)}`, 20, 15 * 60_000);
    const code = otpCode();
    otps.set(email, { hash: sec.hashCode(`${email}:${code}`), exp: Date.now() + 10 * 60_000, attempts: 0 });
    if (cfg.resendKey) {
      const r = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: { Authorization: `Bearer ${cfg.resendKey}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          from: cfg.emailFrom,
          to: [email],
          subject: `Tu código de Pernil: ${code}`,
          text: `Tu código para entrar a Pernil es ${code}. Vence en 10 minutos.`,
          html: `<div style="font-family:system-ui,sans-serif;font-size:16px"><p>Tu código para entrar a <b>Pernil</b>:</p><p style="font-size:32px;font-weight:700;letter-spacing:6px">${code}</p><p style="color:#666">Vence en 10 minutos. Si no lo pediste, ignora este correo.</p></div>`,
        }),
      });
      if (!r.ok) {
        log('err', `Resend respondió ${r.status}: ${await r.text().catch(() => '')}`);
        fail(502, 'No pudimos enviar el correo. Intenta de nuevo en un momento.');
      }
    }
    res.json({ sent: true, expiresInSeconds: 600, resendAfterSeconds: 30, ...(cfg.devCodes && !cfg.resendKey ? { devCode: code } : {}) });
  }));

  router.post('/auth/email/verify', h(async (req, res) => {
    const email = str(req.body?.email, 254, 'Correo').toLowerCase();
    const code = str(req.body?.code, 6, 'Código');
    const o = otps.get(email);
    if (!o || o.exp < Date.now()) fail(401, 'El código expiró. Pide uno nuevo.');
    if (++o.attempts > 5) { otps.delete(email); fail(429, 'Demasiados intentos. Pide un código nuevo.'); }
    if (o.hash !== sec.hashCode(`${email}:${code}`)) fail(401, 'Código incorrecto');
    otps.delete(email);
    const existing = idx(`email:${email}`);
    const user = existing ? store.get('users', existing) : await createUser({ email, name: '', provider: 'email' });
    await claimVerifiedEmail(user);
    res.json(session(user, !existing));
  }));

  // ── Perfil, saldos y movimientos ──
  router.get('/me', ...authed(async (req, res) => {
    let balances = null;
    let balancesError = null;
    try { balances = await chain.balances(req.user.wallet.address); } catch (e) { balancesError = friendlyChainError(e); }
    res.json({ user: publicUser(req.user), balances, balancesError, faucet: { usdc: cfg.faucetUsdc, sol: cfg.faucetSol }, solPerUsd: cfg.solPerUsd });
  }));

  router.patch('/me', ...authed(async (req, res) => {
    const name = str(req.body?.name, 40, 'Nombre');
    const u = req.user;
    u.name = name;
    await store.save('users', u.id, u);
    for (const g of store.all('groups')) {
      const m = D.member(g, u.id);
      if (m && m.name !== name) { m.name = name; await saveGroup(g); }
    }
    res.json({ user: publicUser(u) });
  }));

  router.get('/me/activity', ...authed(async (req, res) => {
    const limit = Math.min(200, Number(req.query.limit) || 100);
    const items = [];
    for (const g of store.all('groups')) {
      if (!D.member(g, req.user.id)) continue;
      for (const a of g.activity) items.push({ ...a, groupCode: g.code, groupName: g.name });
    }
    for (const a of store.get('useract', req.user.id)?.items || []) items.push(a);
    items.sort((a, b) => (a.at < b.at ? 1 : -1));
    res.json({ items: items.slice(0, limit) });
  }));

  // Faucet de devnet: USDC de prueba (acuñado) o un poco de SOL para comisiones.
  router.post('/me/faucet', ...authed(async (req, res) => {
    const currency = req.body?.currency === 'SOL' ? 'SOL' : 'USDC';
    const u = req.user;
    const key = currency === 'SOL' ? 'faucetSolAt' : 'faucetUsdcAt';
    const waitMs = currency === 'SOL' ? 60 * 60_000 : 10 * 60_000;
    const last = u[key] ? Date.parse(u[key]) : 0;
    if (Date.now() - last < waitMs) fail(429, `Ya pediste fondos de prueba. Vuelve en ${Math.ceil((waitMs - (Date.now() - last)) / 60_000)} min.`);
    let sig;
    if (currency === 'USDC') sig = await chain.mintUsdc(u.wallet.address, cfg.faucetUsdc);
    else {
      const adminBal = (await chain.balances(chain.admin.publicKey.toBase58())).sol;
      if (adminBal < cfg.faucetSol + 0.2) fail(503, 'La tesorería de prueba no tiene SOL suficiente. Usa faucet.solana.com.');
      sig = await chain.sendSolFromAdmin(u.wallet.address, cfg.faucetSol);
    }
    u[key] = new Date().toISOString();
    await store.save('users', u.id, u);
    const amount = currency === 'SOL' ? `${cfg.faucetSol} SOL` : `${cfg.faucetUsdc} USDC`;
    await userActivity(u.id, { text: `Recibiste ${amount} de prueba`, type: 'deposit', txSignature: sig });
    res.json({ ok: true, signature: sig, amount });
  }));

  // ── Botes ──
  router.get('/public/groups/:code', h(async (req, res) => {
    const g = getGroup(req.params.code);
    if (!g) fail(404, 'Ese bote no existe o el enlace está mal escrito');
    res.json(D.publicView(g, store.get('users', g.creatorId)?.name || ''));
  }));

  router.get('/groups', ...authed(async (req, res) => {
    const mine = store.all('groups').filter((g) => D.member(g, req.user.id));
    mine.forEach((g) => D.accrue(g));
    mine.sort((a, b) => (a.createdAt < b.createdAt ? 1 : -1));
    res.json({ groups: mine.map(groupView) });
  }));

  router.post('/groups', ...authed(async (req, res) => {
    const u = req.user;
    rateLimit(`create:${u.id}`, 10, 60 * 60_000);
    if (!u.name) fail(400, 'Primero elige tu nombre en el perfil');
    const b = req.body || {};
    const kind = D.KINDS.includes(b.kind) ? b.kind : 'viaje';
    const protocol = b.protocol === 'Kamino' ? 'Kamino' : 'Lulo';
    const currency = b.currency === 'SOL' ? 'SOL' : 'USDC';
    const date = new Date(b.date);
    if (Number.isNaN(date.getTime())) fail(400, 'Fecha inválida');
    let code;
    do code = groupCode(); while (getGroup(code));
    const addrs = chain.programAddresses(code);
    const now = new Date().toISOString();
    const g = {
      code, name: str(b.name, 60, 'Nombre del bote'), kind, quota: num(b.quota, 1, 10_000, 'Cuota'), penalty: num(b.penalty, 0, 1, 'Retención'),
      protocol, apy: D.APY[protocol], currency, date: date.toISOString(), createdAt: now, creatorId: u.id,
      vault: { mode: 'program', address: addrs.vaultAddress, potAddress: addrs.potAddress, programId: addrs.programId, ready: false },
      members: [{ userId: u.id, name: u.name, status: 'invited', joinedAt: now }],
      polls: [{ id: randomId('p_'), question: '¿Qué fecha les cuadra mejor?', options: ['Viernes', 'Sábado', 'Domingo'].map((text) => ({ text, voters: [] })), authorId: u.id, createdAt: now, closed: false }],
      expenses: [], yieldEarned: 0, yieldAt: now, checkInOpen: false, settled: null, activity: [],
    };
    D.addActivity(g, { text: `${u.name} creó el bote`, type: 'info', actorId: u.id });
    await saveGroup(g);
    // La bóveda on-chain se prepara aquí; si la red falla, se reintenta antes del primer pago.
    try { await ensureVaultReady(g); } catch (e) { log('warn', `Bóveda de ${code} pendiente: ${e.message}`); }
    res.status(201).json({ group: groupView(g) });
  }));

  router.get('/groups/:code', ...authed(async (req, res) => {
    res.json({ group: groupView(requireGroup(req.params.code, req.user)) });
  }));

  const mutate = (fn) => authed((req, res) => withLock(String(req.params.code).toUpperCase(), async () => {
    const g = requireGroup(req.params.code, req.user, { memberOnly: !fn.public });
    const extra = await fn(g, req, res);
    if (res.headersSent) return;
    await saveGroup(g);
    res.json({ group: groupView(g), ...(extra || {}) });
  }));

  const join = async (g, req) => {
    requireOpen(g);
    const u = req.user;
    if (!u.name) fail(400, 'Primero elige tu nombre en el perfil');
    if (!D.member(g, u.id)) {
      if (g.members.length >= 50) fail(409, 'Este bote ya está lleno');
      g.members.push({ userId: u.id, name: u.name, status: 'invited', joinedAt: new Date().toISOString() });
      D.addActivity(g, { text: `${u.name} se unió al bote`, type: 'info', actorId: u.id });
    }
  };
  join.public = true;
  router.post('/groups/:code/join', ...mutate(join));

  router.patch('/groups/:code/protocol', ...mutate(async (g, req) => {
    requireOpen(g);
    requireCreator(g, req.user);
    const protocol = req.body?.protocol === 'Kamino' ? 'Kamino' : 'Lulo';
    if (protocol !== g.protocol) {
      g.protocol = protocol;
      g.apy = D.APY[protocol];
      D.addActivity(g, { text: `Estrategia actualizada a ${protocol} (${(g.apy * 100).toFixed(1)}% anual)`, type: 'yield', actorId: req.user.id });
    }
  }));

  router.post('/groups/:code/fast-forward', ...mutate(async (g, req) => {
    requireOpen(g);
    requireCreator(g, req.user);
    const days = num(req.body?.days ?? 30, 1, 90, 'Días');
    g.yieldEarned += (D.stats(g).vault * g.apy * days) / 365;
    D.addActivity(g, { text: `Se simularon +${days} días de rendimiento (devnet)`, type: 'yield', actorId: req.user.id });
  }));

  // Pago desde una wallet externa conectada: el servidor arma la transacción y el usuario la firma.
  router.post('/groups/:code/deposit/prepare', ...authed(async (req, res) => {
    const g = requireGroup(req.params.code, req.user);
    requireOpen(g);
    if (D.member(g, req.user.id).status !== 'invited') fail(409, 'Ya aportaste tu cuota');
    if (req.user.wallet.custodial) fail(400, 'Tu cuenta usa saldo Pernil: paga desde la opción de saldo');
    await ensureVaultReady(g);
    const dep = await newDeposit(g, req.user, 'wallet');
    const transaction = g.vault.mode === 'program'
      ? await chain.buildProgramDepositTx({ payer: req.user.wallet.address, code: g.code, currency: g.currency, reference: dep.reference })
      : await chain.buildDepositTx({ payer: req.user.wallet.address, vault: g.vault.address, amountUsd: dep.amountUsd, currency: g.currency, reference: dep.reference });
    res.json({ transaction, reference: dep.reference, amountUsd: dep.amountUsd, currency: g.currency, display: chain.displayAmount(dep.amountUsd, g.currency) });
  }));

  // Enlace de cobro Solana Pay: QR que cualquier wallet compatible puede pagar.
  router.post('/groups/:code/deposit/link', ...authed(async (req, res) => {
    const g = requireGroup(req.params.code, req.user);
    requireOpen(g);
    if (D.member(g, req.user.id).status !== 'invited') fail(409, 'Ya aportaste tu cuota');
    await ensureVaultReady(g);
    const dep = await newDeposit(g, req.user, 'solana-pay');
    const url = chain.payUrl({ vault: g.vault.address, amountUsd: dep.amountUsd, currency: g.currency, reference: dep.reference, label: 'Pernil', message: `Cuota de ${req.user.name} · ${g.name}` });
    res.json({ url, reference: dep.reference, display: chain.displayAmount(dep.amountUsd, g.currency), vault: g.vault.address });
  }));

  router.post('/groups/:code/deposit/confirm', ...authed(async (req, res) => {
    const dep = store.get('deposits', String(req.body?.reference || ''));
    if (!dep || dep.userId !== req.user.id || dep.code !== String(req.params.code).toUpperCase()) fail(404, 'No encontramos ese cobro');
    let signature = req.body?.signature ? String(req.body.signature) : null;
    if (!signature && dep.status !== 'confirmed') {
      signature = await chain.findReference(dep.reference).catch(() => null);
      if (!signature) return res.status(202).json({ status: 'pending', group: groupView(getGroup(dep.code)) });
    }
    const r = dep.status === 'confirmed' ? { ok: true, already: true } : await confirmDeposit(dep, signature);
    if (!r.ok) fail(409, r.error);
    res.json({ status: 'confirmed', refunded: r.refunded || null, group: groupView(getGroup(dep.code)) });
  }));

  // Pago con el saldo de la wallet custodiada (cuentas de Google o correo).
  router.post('/groups/:code/deposit/custodial', ...authed(async (req, res) => {
    const u = req.user;
    if (!u.wallet.custodial) fail(400, 'Tu cuenta usa una wallet propia: firma el pago desde ella');
    const code = String(req.params.code).toUpperCase();
    const out = await withLock(code, async () => {
      const g = requireGroup(code, u);
      requireOpen(g);
      if (D.member(g, u.id).status !== 'invited') fail(409, 'Ya aportaste tu cuota');
      await ensureVaultReady(g);
      const bal = await chain.balances(u.wallet.address);
      const need = g.currency === 'SOL' ? g.quota * cfg.solPerUsd : g.quota;
      if ((g.currency === 'SOL' ? bal.sol : bal.usdc) + 1e-9 < need) fail(402, `Saldo insuficiente: necesitas ${chain.displayAmount(g.quota, g.currency)}. Recarga fondos de prueba.`);
      const dep = await newDeposit(g, u, 'custodial');
      const memberKeypair = sec.keypairFrom(u.wallet.secretEnc);
      const signature = g.vault.mode === 'program'
        ? await chain.depositCustodialToProgram({ memberKeypair, code: g.code, currency: g.currency, reference: dep.reference })
        : await chain.transferFrom({ fromKeypair: memberKeypair, to: g.vault.address, amountUsd: dep.amountUsd, currency: g.currency, reference: dep.reference });
      const r = await confirmDepositInner(dep, signature);
      if (!r.ok) fail(409, r.error);
      return { signature };
    });
    res.json({ status: 'confirmed', signature: out.signature, group: groupView(getGroup(code)) });
  }));

  router.post('/groups/:code/cancel', ...mutate(async (g, req) => {
    requireOpen(g);
    const targetId = req.body?.userId && req.body.userId !== req.user.id ? String(req.body.userId) : req.user.id;
    if (targetId !== req.user.id) {
      requireCreator(g, req.user);
      if (!g.checkInOpen) fail(409, 'Solo puedes marcar ausencias cuando la confirmación de asistencia está abierta');
    }
    const m = D.member(g, targetId);
    if (!m || m.status !== 'paid') fail(409, 'Solo aplica para aportes confirmados sin check-in');
    const refund = g.quota * (1 - g.penalty);
    if (D.stats(g).vault < refund) fail(409, 'El bote ya cubrió gastos con estos fondos y no permite cancelar');
    const queued = await queuePayout(g, { id: `cancel:${g.code}:${targetId}`, toUserId: targetId, amountUsd: refund, reason: 'penalty', label: 'Reembolso por cancelación' });
    m.status = 'flaked';
    D.addActivity(g, { text: `${targetId === req.user.id ? `${m.name} canceló su asistencia` : `${m.name} no asistió`}: ${(g.quota * g.penalty).toFixed(2)} USD quedan para el grupo`, type: 'penalty', actorId: targetId });
    await saveGroup(g);
    return { payout: payoutView(await execPayout(g, queued.id)) };
  }));

  // ── Votaciones ──
  router.post('/groups/:code/polls', ...mutate(async (g, req) => {
    requireOpen(g);
    const question = str(req.body?.question, 120, 'Pregunta');
    const opts = (Array.isArray(req.body?.options) ? req.body.options : []).map((o) => String(o || '').trim()).filter(Boolean);
    if (opts.length < 2 || opts.length > 6 || opts.some((o) => o.length > 60)) fail(400, 'Agrega entre 2 y 6 opciones');
    g.polls.unshift({ id: randomId('p_'), question, options: opts.map((text) => ({ text, voters: [] })), authorId: req.user.id, createdAt: new Date().toISOString(), closed: false });
    D.addActivity(g, { text: `Nueva votación: ${question}`, type: 'vote', actorId: req.user.id });
  }));

  router.post('/groups/:code/polls/:pollId/vote', ...mutate(async (g, req) => {
    requireOpen(g);
    const p = g.polls.find((x) => x.id === req.params.pollId);
    if (!p || p.closed) fail(409, 'Esta votación ya cerró');
    const i = num(req.body?.option, 0, p.options.length - 1, 'Opción');
    const already = p.options[i].voters.includes(req.user.id);
    p.options.forEach((o) => { o.voters = o.voters.filter((v) => v !== req.user.id); });
    if (!already) p.options[i].voters.push(req.user.id);
  }));

  router.post('/groups/:code/polls/:pollId/close', ...mutate(async (g, req) => {
    requireOpen(g);
    const p = g.polls.find((x) => x.id === req.params.pollId);
    if (!p || p.closed) fail(409, 'Esta votación ya cerró');
    if (p.authorId !== req.user.id && g.creatorId !== req.user.id) fail(403, 'Solo quien creó la votación o el bote puede cerrarla');
    p.closed = true;
    const counts = p.options.map((o) => o.voters.length);
    const max = Math.max(...counts);
    const winners = p.options.filter((o) => o.voters.length === max && max > 0);
    const msg = max === 0 ? `Votación cerrada sin votos: ${p.question}` : winners.length > 1 ? `Empate (${winners.map((w) => w.text).join(' · ')}) en: ${p.question}` : `Ganó «${winners[0].text}» en: ${p.question}`;
    D.addActivity(g, { text: msg, type: 'vote', actorId: req.user.id });
  }));

  // ── Gastos ──
  async function settleExpenseIfApproved(g, e) {
    if (D.resolveExpense(g, e) !== 'paid') return null;
    D.addActivity(g, { text: `Reembolso aprobado: ${e.amount.toFixed(2)} USD por ${e.desc}`, type: 'expense' });
    const queued = await queuePayout(g, { id: `expense:${g.code}:${e.id}`, toUserId: e.payerId, amountUsd: e.amount, reason: 'expense', label: `Reembolso de ${e.desc}` });
    await saveGroup(g);
    const p = queued && (await execPayout(g, queued.id));
    if (p?.signature) e.txSignature = p.signature;
    return payoutView(p);
  }

  router.post('/groups/:code/expenses', ...mutate(async (g, req) => {
    requireOpen(g);
    if (!D.isContributor(D.member(g, req.user.id))) fail(403, 'Primero aporta tu cuota para pedir reembolsos');
    const amount = num(req.body?.amount, 0.01, 1_000_000, 'Monto');
    const vault = D.stats(g).vault;
    if (amount > vault) fail(409, `El monto supera el saldo disponible en el bote ($${vault.toFixed(2)})`);
    const e = {
      id: randomId('e_'), payerId: req.user.id, desc: str(req.body?.desc, 80, 'Descripción'), amount: D.round2(amount),
      category: D.CATEGORIES.includes(req.body?.category) ? req.body.category : 'Otro', hasReceipt: req.body?.hasReceipt !== false,
      yes: [req.user.id], no: [], status: 'pending', at: new Date().toISOString(), txSignature: null,
    };
    g.expenses.unshift(e);
    D.addActivity(g, { text: `${req.user.name} pidió reembolso: ${e.desc} (${e.amount.toFixed(2)} USD)`, type: 'expense', actorId: req.user.id });
    return { payout: await settleExpenseIfApproved(g, e) };
  }));

  router.post('/groups/:code/expenses/:expenseId/vote', ...mutate(async (g, req) => {
    requireOpen(g);
    if (!D.isContributor(D.member(g, req.user.id))) fail(403, 'Solo quienes aportaron pueden votar gastos');
    const e = g.expenses.find((x) => x.id === req.params.expenseId);
    if (!e || e.status !== 'pending') fail(409, 'Este gasto ya se resolvió');
    const ok = req.body?.approve === true;
    e.yes = e.yes.filter((v) => v !== req.user.id);
    e.no = e.no.filter((v) => v !== req.user.id);
    (ok ? e.yes : e.no).push(req.user.id);
    return { payout: await settleExpenseIfApproved(g, e) };
  }));

  // ── Asistencia y cierre ──
  router.post('/groups/:code/checkin/open', ...mutate(async (g, req) => {
    requireOpen(g);
    requireCreator(g, req.user);
    if (!g.checkInOpen) {
      g.checkInOpen = true;
      D.addActivity(g, { text: 'Confirmación de asistencia habilitada', type: 'info', actorId: req.user.id });
    }
  }));

  router.post('/groups/:code/checkin', ...mutate(async (g, req) => {
    requireOpen(g);
    if (!g.checkInOpen) fail(409, 'La confirmación de asistencia aún no está abierta');
    const all = req.body?.all === true;
    const targetId = req.body?.userId ? String(req.body.userId) : req.user.id;
    if (all || targetId !== req.user.id) requireCreator(g, req.user);
    const targets = all ? D.by(g, 'paid') : [D.member(g, targetId)].filter((m) => m && m.status === 'paid');
    if (!targets.length && !all) fail(409, 'Solo quienes aportaron pueden confirmar asistencia');
    if (g.vault.mode === 'program') {
      for (const m of targets) {
        const u = store.get('users', m.userId);
        if (u?.wallet?.address) {
          await chain.checkInProgram({ code: g.code, memberAddress: u.wallet.address })
            .catch((e) => log('warn', `CheckIn on-chain ${g.code}/${m.userId}: ${e.message}`));
        }
      }
    }
    targets.forEach((m) => { m.status = 'attended'; });
    if (targets.length) D.addActivity(g, { text: targets.length === 1 ? `${targets[0].name} confirmó su llegada` : `${targets.length} asistentes confirmaron llegada`, type: 'deposit', actorId: req.user.id });
  }));

  router.post('/groups/:code/settle', ...mutate(async (g, req) => {
    requireOpen(g);
    requireCreator(g, req.user);
    if (!g.checkInOpen || !D.by(g, 'attended').length) fail(409, 'Confirma al menos un asistente antes de cerrar el bote');
    const noShows = D.by(g, 'paid');
    noShows.forEach((m) => { m.status = 'flaked'; });
    const s = D.computeSettlement({ ...g, settled: true });
    g.settled = { ...s, at: new Date().toISOString(), by: req.user.id, noShows: noShows.map((m) => m.userId), yieldTopUp: { status: s.yieldEarned > 0 ? 'pending' : 'skipped' } };
    for (const m of g.members) {
      if (m.status === 'attended') await queuePayout(g, { id: `settle:${g.code}:${m.userId}`, toUserId: m.userId, amountUsd: s.perAttendee, reason: 'settlement', label: 'Reparto del bote' });
      else if (noShows.includes(m)) await queuePayout(g, { id: `settle:${g.code}:${m.userId}`, toUserId: m.userId, amountUsd: s.flakerRefund, reason: 'penalty', label: 'Devolución sin asistencia' });
    }
    D.addActivity(g, { text: `Bote cerrado: ${s.perAttendee.toFixed(2)} USD para cada asistente`, type: 'settlement', actorId: req.user.id });
    await saveGroup(g);
    const payouts = await runSettlementPayouts(g);
    return { payouts: payouts.map(payoutView) };
  }));

  // El rendimiento simulado entra primero a la bóveda; sin él los repartos no alcanzarían.
  async function runSettlementPayouts(g) {
    const s = g.settled;
    if (s.yieldTopUp?.status === 'pending' || s.yieldTopUp?.status === 'failed') {
      try {
        s.yieldTopUp = { status: 'confirmed', signature: await chain.topUpVault(g.vault.address, s.yieldEarned, g.currency) };
        await saveGroup(g);
      } catch (e) {
        s.yieldTopUp = { status: 'failed', error: friendlyChainError(e), at: new Date().toISOString() };
        await saveGroup(g);
        return store.all('payouts').filter((p) => p.code === g.code && p.id.startsWith('settle:'));
      }
    }
    const out = [];
    for (const p of store.all('payouts').filter((x) => x.code === g.code && x.id.startsWith('settle:'))) out.push(await execPayout(g, p.id));
    return out;
  }

  router.get('/groups/:code/vault', ...authed(async (req, res) => {
    const g = requireGroup(req.params.code, req.user);
    const b = await chain.balances(g.vault.address);
    res.json({
      address: g.vault.address,
      potAddress: g.vault.potAddress || null,
      programId: g.vault.programId || null,
      mode: g.vault.mode || 'keypair',
      currency: g.currency,
      balance: g.currency === 'SOL' ? b.sol : b.usdc,
      ready: !!g.vault.ready,
    });
  }));

  router.get('/groups/:code/payouts', ...authed(async (req, res) => {
    const g = requireGroup(req.params.code, req.user);
    res.json({ payouts: store.all('payouts').filter((p) => p.code === g.code).map((p) => ({ ...payoutView(p), toUserId: p.toUserId, label: p.label, reason: p.reason })) });
  }));

  // ── Tareas de respaldo: confirmar cobros por reference y reintentar pagos fallidos ──
  let workerBusy = false;
  async function worker() {
    if (workerBusy) return;
    workerBusy = true;
    try {
      const now = Date.now();
      for (const dep of store.all('deposits').filter((d) => d.status === 'pending')) {
        if (now - Date.parse(dep.createdAt) > 2 * 60 * 60_000) {
          dep.status = 'expired';
          await store.save('deposits', dep.reference, dep);
          continue;
        }
        const sig = await chain.findReference(dep.reference).catch(() => null);
        if (sig) await confirmDeposit(dep, sig).catch((e) => log('warn', `Cobro ${dep.reference}: ${e.message}`));
      }
      for (const p of store.all('payouts').filter((x) => x.status !== 'confirmed' && x.attempts < 12)) {
        const backoff = Math.min(30 * 60_000, 30_000 * 2 ** p.attempts);
        if (p.lastAttemptAt && now - Date.parse(p.lastAttemptAt) < backoff) continue;
        if (p.code && p.id.startsWith('settle:')) {
          const g = getGroup(p.code);
          if (g?.settled && g.settled.yieldTopUp?.status !== 'confirmed' && g.settled.yieldTopUp?.status !== 'skipped') continue; // primero el rendimiento
        }
        await withLock(p.code, async () => { const g = getGroup(p.code); if (g) await execPayout(g, p.id); });
      }
      for (const g of store.all('groups').filter((x) => x.settled && x.settled.yieldTopUp?.status === 'failed')) {
        if (now - Date.parse(g.settled.yieldTopUp.at || 0) < 60_000) continue;
        await withLock(g.code, () => runSettlementPayouts(g));
      }
    } catch (e) {
      log('warn', `Worker: ${e.message}`);
    } finally {
      workerBusy = false;
    }
  }

  app.use('/api', router);
  const ready = store.init().then(() => {
    setInterval(worker, 20_000).unref();
    return { store };
  });
  return { ready, store };
}

module.exports = { mountApi };
