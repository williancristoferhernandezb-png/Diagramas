// server.js — Backend real de Pernil conectado a Solana Devnet
const express = require('express');
const fs = require('fs');
const {
  Connection, Keypair, PublicKey, Transaction, SystemProgram,
  sendAndConfirmTransaction, LAMPORTS_PER_SOL, clusterApiUrl
} = require('@solana/web3.js');
const {
  createMint, getOrCreateAssociatedTokenAccount, mintTo,
  transfer: splTransfer, getAccount, TOKEN_PROGRAM_ID
} = require('@solana/spl-token');
const path = require('path');

const app = express();
app.set('trust proxy', 1);
// CORS: ALLOWED_ORIGINS="https://mi-app.vercel.app,http://localhost:8080" (vacío = cualquier origen).
const ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGINS || '').split(',').map((s) => s.trim()).filter(Boolean);
app.use((req, res, next) => {
  const origin = req.headers.origin;
  if (!ALLOWED_ORIGINS.length) res.header('Access-Control-Allow-Origin', '*');
  else if (origin && ALLOWED_ORIGINS.includes(origin)) {
    res.header('Access-Control-Allow-Origin', origin);
    res.header('Vary', 'Origin');
  }
  res.header('Access-Control-Allow-Methods', 'GET, POST, PATCH, OPTIONS');
  res.header('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-Admin-Key');
  res.header('X-Content-Type-Options', 'nosniff');
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public')));

// Health check para el hosting: no llama a Solana, así un RPC lento no tumba el servicio.
app.get('/healthz', (req, res) => res.json({ ok: true }));

// ═══════════════════════════════════════════
//  CONEXIÓN REAL A SOLANA DEVNET
//  Intentamos varios RPCs para airdrop
// ═══════════════════════════════════════════
const RPC_URLS = [
  ...(process.env.SOLANA_RPC_URL ? [process.env.SOLANA_RPC_URL] : []),
  clusterApiUrl('devnet'),
];

const connection = new Connection(RPC_URLS[0], 'confirmed');

// ═══════════════════════════════════════════
//  PERSISTIR WALLET (no crear nueva cada vez)
// ═══════════════════════════════════════════
const WALLET_FILE = path.join(__dirname, '.admin-wallet.json');

// En producción la clave llega por variable de entorno (el disco del hosting es efímero).
// Formato: el mismo array JSON de 64 números que guarda .admin-wallet.json.
function loadWalletFromEnv() {
  const raw = process.env.ADMIN_WALLET_SECRET;
  if (!raw) return null;
  try {
    return Keypair.fromSecretKey(Uint8Array.from(JSON.parse(raw)));
  } catch (e) {
    // Sin detalles del error: podría incluir parte de la clave en los logs.
    throw new Error('ADMIN_WALLET_SECRET inválida: se espera un array JSON de 64 números.');
  }
}

function saveWallet(keypair) {
  fs.writeFileSync(WALLET_FILE, JSON.stringify(Array.from(keypair.secretKey)));
}

function loadWallet() {
  try {
    if (fs.existsSync(WALLET_FILE)) {
      const data = JSON.parse(fs.readFileSync(WALLET_FILE, 'utf-8'));
      return Keypair.fromSecretKey(Uint8Array.from(data));
    }
  } catch (e) {}
  return null;
}

// ═══════════════════════════════════════════
//  AIRDROP CON MÚLTIPLES ESTRATEGIAS
// ═══════════════════════════════════════════
async function tryAirdrop(publicKey, solAmount) {
  const errors = [];

  // Estrategia 1: RPC airdrop con diferentes RPCs
  for (const rpcUrl of RPC_URLS) {
    try {
      logTx('info', `Intentando airdrop via RPC: ${rpcUrl.slice(0,45)}...`);
      const conn = new Connection(rpcUrl, 'confirmed');
      const sig = await conn.requestAirdrop(publicKey, solAmount * LAMPORTS_PER_SOL);
      const latestBlockhash = await conn.getLatestBlockhash();
      await conn.confirmTransaction({
        signature: sig,
        blockhash: latestBlockhash.blockhash,
        lastValidBlockHeight: latestBlockhash.lastValidBlockHeight,
      });
      logTx('tx', `Airdrop confirmado via RPC!`, sig);
      return sig;
    } catch (e) {
      errors.push(`RPC ${rpcUrl.slice(0,30)}: ${e.message.slice(0,80)}`);
      logTx('warn', `RPC falló: ${e.message.slice(0,80)}`);
    }
  }

  // Estrategia 2: Faucet API web de Solana
  const faucetUrls = [
    { url: 'https://faucet.solana.com/api/v1/fund', body: { wallet: publicKey.toBase58(), network: 'devnet', amount: solAmount } },
    { url: 'https://api.devnet.solana.com', body: { jsonrpc: '2.0', id: 1, method: 'requestAirdrop', params: [publicKey.toBase58(), solAmount * LAMPORTS_PER_SOL] } },
  ];

  for (const { url, body } of faucetUrls) {
    try {
      logTx('info', `Intentando faucet API: ${url.slice(0,45)}...`);
      const resp = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
      if (resp.ok) {
        const data = await resp.json();
        if (data.result || data.signature || data.txHash) {
          logTx('info', 'Faucet respondió OK, esperando confirmación...');
          await waitForBalance(publicKey, 0.01 * LAMPORTS_PER_SOL);
          return data.result || data.signature || data.txHash || 'faucet-ok';
        }
      }
      const errText = await resp.text();
      errors.push(`Faucet ${url.slice(0,30)}: ${resp.status}`);
    } catch (e) {
      errors.push(`Faucet: ${e.message.slice(0,60)}`);
    }
  }

  return null; // No se pudo, devolver null en vez de throw
}

async function waitForBalance(publicKey, minLamports, maxRetries = 12) {
  for (let i = 0; i < maxRetries; i++) {
    const bal = await connection.getBalance(publicKey);
    if (bal >= minLamports) return bal;
    await new Promise(r => setTimeout(r, 2000));
  }
  return await connection.getBalance(publicKey);
}

// Estado del servidor
let serverState = {
  connected: false,
  slot: 0,
  adminWallet: null,       // Keypair del organizador
  usdcMint: null,          // Mint address del USDC de prueba
  botes: [],               // Botes creados
  txLog: [],               // Historial de transacciones
};

// Wallet admin: variable de entorno > archivo local > nueva.
const envWallet = loadWalletFromEnv();
const savedWallet = envWallet ? null : loadWallet();
if (envWallet) {
  serverState.adminWallet = envWallet;
  logTx('info', `Wallet admin cargada de ADMIN_WALLET_SECRET: ${envWallet.publicKey.toBase58()}`);
} else if (savedWallet) {
  serverState.adminWallet = savedWallet;
  logTx('info', `Wallet admin cargada de archivo: ${savedWallet.publicKey.toBase58()}`);
} else {
  const freshWallet = Keypair.generate();
  serverState.adminWallet = freshWallet;
  saveWallet(freshWallet);
  logTx('info', `Wallet vault generada automáticamente en .admin-wallet.json: ${freshWallet.publicKey.toBase58()}`);
  if (process.env.RENDER) logTx('warn', 'Define ADMIN_WALLET_SECRET: esta wallet se perderá en el próximo reinicio.');
}

// Mint USDC de prueba ya creado: evita repetir el setup tras cada reinicio.
if (process.env.USDC_MINT) {
  serverState.usdcMint = new PublicKey(process.env.USDC_MINT.trim());
  logTx('info', `USDC mint cargado de USDC_MINT: ${serverState.usdcMint.toBase58()}`);
}

// ═══════════════════════════════════════════
//  PERSISTENCIA DE BOTES (archivo JSON)
//  Guarda los botes en disco para que sobrevivan
//  reinicios del servidor.
// ═══════════════════════════════════════════
const BOTES_FILE = path.join(__dirname, '.botes-data.json');
const STATE_FILE = path.join(__dirname, '.server-state.json');

// Persistir estado general (usdcMint, etc.)
function saveServerState() {
  try {
    const data = {
      usdcMint: serverState.usdcMint ? serverState.usdcMint.toBase58() : null,
    };
    fs.writeFileSync(STATE_FILE, JSON.stringify(data, null, 2));
  } catch (err) {
    logTx('err', `Error guardando estado: ${err.message}`);
  }
}

function loadServerState() {
  try {
    if (!fs.existsSync(STATE_FILE)) return;
    const raw = JSON.parse(fs.readFileSync(STATE_FILE, 'utf-8'));
    if (raw.usdcMint && !serverState.usdcMint) {
      serverState.usdcMint = new PublicKey(raw.usdcMint);
      logTx('info', `USDC mint cargado de disco: ${raw.usdcMint}`);
    }
  } catch (err) {
    logTx('err', `Error cargando estado: ${err.message}`);
  }
}

// Cargar estado persistido (complementa las env vars)
loadServerState();

function saveBotes() {
  try {
    const data = serverState.botes.map(b => ({
      id: b.id,
      nombre: b.nombre,
      depositoUsdc: b.depositoUsdc,
      multaPct: b.multaPct,
      currency: b.currency,
      bovedaSecret: Array.from(b.boveda.secretKey),
      bovedaPublicKey: b.bovedaPublicKey,
      bovedaTokenAccount: b.bovedaTokenAccount,
      estado: b.estado,
      miembros: b.miembros,
      createdAt: b.createdAt,
      groupId: b.groupId || null,
    }));
    fs.writeFileSync(BOTES_FILE, JSON.stringify(data, null, 2));
  } catch (err) {
    logTx('err', `Error guardando botes: ${err.message}`);
  }
}

function loadBotes() {
  try {
    if (!fs.existsSync(BOTES_FILE)) return [];
    const raw = JSON.parse(fs.readFileSync(BOTES_FILE, 'utf-8'));
    return raw.map(b => ({
      ...b,
      boveda: Keypair.fromSecretKey(Uint8Array.from(b.bovedaSecret)),
      bovedaSecret: undefined, // no mantener en memoria
    }));
  } catch (err) {
    logTx('err', `Error cargando botes: ${err.message}`);
    return [];
  }
}

// Cargar botes guardados al iniciar
serverState.botes = loadBotes();
if (serverState.botes.length > 0) {
  logTx('info', `${serverState.botes.length} bote(s) cargados de disco`);
}

// ═══════════════════════════════════════════
//  API: Status de conexión
// ═══════════════════════════════════════════
// ═══════════════════════════════════════════
//  API principal (auth, botes compartidos, cobros y pagos): src/api.js
// ═══════════════════════════════════════════
const { mountApi } = require('./src/api');
const api = mountApi(app, {
  connection,
  getAdmin: () => serverState.adminWallet,
  getUsdcMint: () => serverState.usdcMint,
  log: logTx,
  baseDir: __dirname,
});

// Las rutas antiguas mueven fondos sin saber quién llama: solo con X-Admin-Key = ADMIN_API_KEY.
// En local (sin RENDER ni NODE_ENV=production) siguen abiertas para pruebas.
const IS_PROD = !!process.env.RENDER || process.env.NODE_ENV === 'production';
function requireAdmin(req, res, next) {
  const key = process.env.ADMIN_API_KEY;
  if (key ? req.headers['x-admin-key'] === key : !IS_PROD) return next();
  res.status(403).json({ error: 'Ruta administrativa: requiere X-Admin-Key' });
}
app.use([
  '/api/wallet', '/api/setup', '/api/bote', '/api/botes', '/api/log', '/api/explorer',
  '/api/vault/refund', '/api/vault/refund-usdc', '/api/vault/settle', '/api/vault/settle-usdc', '/api/vault/record-deposit',
  // Acuñar USDC sin límite: solo administración. Los usuarios usan /api/me/faucet (con sesión y límite).
  '/api/mint-test-usdc',
], requireAdmin);

app.get('/api/status', async (req, res) => {
  try {
    const slot = await connection.getSlot();
    const version = await connection.getVersion();
    const perf = await connection.getRecentPerformanceSamples(1);
    const tps = perf[0] ? Math.round(perf[0].numTransactions / perf[0].samplePeriodSecs) : 0;

    serverState.connected = true;
    serverState.slot = slot;

    // Balance del admin
    let adminSOL = 0;
    if (serverState.adminWallet) {
      try {
        adminSOL = await connection.getBalance(serverState.adminWallet.publicKey);
      } catch(e) {}
    }

    res.json({
      connected: true,
      cluster: 'devnet',
      rpc: RPC_URLS[0],
      slot,
      version: version['solana-core'],
      tps,
      adminWallet: serverState.adminWallet ? serverState.adminWallet.publicKey.toBase58() : null,
      adminSOL: adminSOL / LAMPORTS_PER_SOL,
      usdcMint: serverState.usdcMint ? serverState.usdcMint.toBase58() : null,
      programId: require('./src/program').getProgramId().toBase58(),
      botes: serverState.botes.length,
      txCount: serverState.txLog.length,
      setupComplete: !!(serverState.adminWallet && serverState.usdcMint),
      walletReady: !!serverState.adminWallet,
      hasSol: adminSOL > 0.01 * LAMPORTS_PER_SOL,
    });
  } catch (err) {
    res.json({ connected: false, error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Paso 1A — Crear wallet (sin airdrop)
// ═══════════════════════════════════════════
app.post('/api/wallet/create', async (req, res) => {
  try {
    // Reusar wallet existente si tiene la misma sesión
    if (serverState.adminWallet) {
      const bal = await connection.getBalance(serverState.adminWallet.publicKey);
      return res.json({
        success: true,
        reused: true,
        wallet: serverState.adminWallet.publicKey.toBase58(),
        solBalance: bal / LAMPORTS_PER_SOL,
        hasSol: bal > 0.01 * LAMPORTS_PER_SOL,
      });
    }

    const admin = Keypair.generate();
    serverState.adminWallet = admin;
    saveWallet(admin);
    logTx('info', `Wallet admin creada: ${admin.publicKey.toBase58()}`);

    res.json({
      success: true,
      reused: false,
      wallet: admin.publicKey.toBase58(),
      solBalance: 0,
      hasSol: false,
    });
  } catch (err) {
    logTx('err', `Error creando wallet: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Paso 1B — Intentar airdrop automático
// ═══════════════════════════════════════════
app.post('/api/wallet/airdrop', async (req, res) => {
  try {
    if (!serverState.adminWallet) {
      return res.status(400).json({ error: 'Crea la wallet primero' });
    }

    const pk = serverState.adminWallet.publicKey;

    // Verificar si ya tiene SOL
    const currentBal = await connection.getBalance(pk);
    if (currentBal >= 0.5 * LAMPORTS_PER_SOL) {
      return res.json({
        success: true,
        message: 'Ya tienes SOL suficiente',
        solBalance: currentBal / LAMPORTS_PER_SOL,
        method: 'existing',
      });
    }

    const sig = await tryAirdrop(pk, 2);

    const newBal = await connection.getBalance(pk);
    if (newBal >= 0.01 * LAMPORTS_PER_SOL) {
      res.json({
        success: true,
        solBalance: newBal / LAMPORTS_PER_SOL,
        tx: sig,
        method: 'auto',
      });
    } else {
      res.json({
        success: false,
        message: 'El airdrop automático no funcionó. Usa el faucet manual.',
        wallet: pk.toBase58(),
        solBalance: 0,
      });
    }
  } catch (err) {
    logTx('err', `Error airdrop: ${err.message}`);
    res.status(500).json({ error: err.message, wallet: serverState.adminWallet?.publicKey.toBase58() });
  }
});

// ═══════════════════════════════════════════
//  API: Paso 1C — Verificar balance (manual check)
// ═══════════════════════════════════════════
app.get('/api/wallet/check', async (req, res) => {
  try {
    if (!serverState.adminWallet) {
      return res.json({ hasSol: false, solBalance: 0, wallet: null });
    }
    const bal = await connection.getBalance(serverState.adminWallet.publicKey);
    res.json({
      wallet: serverState.adminWallet.publicKey.toBase58(),
      solBalance: bal / LAMPORTS_PER_SOL,
      hasSol: bal >= 0.01 * LAMPORTS_PER_SOL,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Paso 1D — Crear USDC (después de tener SOL)
// ═══════════════════════════════════════════
app.post('/api/setup/usdc', async (req, res) => {
  try {
    const admin = serverState.adminWallet;
    if (!admin) return res.status(400).json({ error: 'Crea la wallet primero' });

    const bal = await connection.getBalance(admin.publicKey);
    if (bal < 0.01 * LAMPORTS_PER_SOL) {
      return res.status(400).json({
        error: 'Necesitas SOL primero. Usa el faucet manual.',
        wallet: admin.publicKey.toBase58(),
        solBalance: bal / LAMPORTS_PER_SOL,
      });
    }

    // Si ya hay mint, reusar
    if (serverState.usdcMint) {
      return res.json({
        success: true,
        reused: true,
        usdcMint: serverState.usdcMint.toBase58(),
        adminWallet: admin.publicKey.toBase58(),
      });
    }

    logTx('info', 'Creando mint USDC de prueba (SPL Token, 6 decimales)...');
    const usdcMint = await createMint(
      connection,
      admin,            // payer
      admin.publicKey,   // mint authority
      null,              // freeze authority
      6                  // decimals (como USDC real)
    );
    serverState.usdcMint = usdcMint;
    logTx('tx', `USDC Mint creado: ${usdcMint.toBase58()}`);
    saveServerState(); // Persistir usdcMint

    // Crear cuenta de token para el admin
    const adminTokenAccount = await getOrCreateAssociatedTokenAccount(
      connection, admin, usdcMint, admin.publicKey
    );
    logTx('info', `Token Account admin: ${adminTokenAccount.address.toBase58()}`);

    // Mintear 10,000 USDC de prueba
    logTx('info', 'Minteando 10,000 USDC de prueba...');
    const mintSig = await mintTo(
      connection, admin, usdcMint, adminTokenAccount.address, admin, 10000_000000
    );
    logTx('tx', `10,000 USDC minteados`, mintSig);

    const tokenBalance = await connection.getTokenAccountBalance(adminTokenAccount.address);
    const solBalance = await connection.getBalance(admin.publicKey);

    res.json({
      success: true,
      adminWallet: admin.publicKey.toBase58(),
      adminSOL: solBalance / LAMPORTS_PER_SOL,
      usdcMint: usdcMint.toBase58(),
      usdcBalance: tokenBalance.value.uiAmount,
      tokenAccount: adminTokenAccount.address.toBase58(),
      mintTx: mintSig,
    });
  } catch (err) {
    logTx('err', `Error setup USDC: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Setup completo legacy (intenta todo)
// ═══════════════════════════════════════════
app.post('/api/setup', async (req, res) => {
  try {
    logTx('info', 'Iniciando setup completo...');

    // 1. Crear o reusar wallet
    let admin = serverState.adminWallet;
    if (!admin) {
      admin = Keypair.generate();
      serverState.adminWallet = admin;
      saveWallet(admin);
    }
    logTx('info', `Wallet: ${admin.publicKey.toBase58()}`);

    // 2. Verificar balance
    let balance = await connection.getBalance(admin.publicKey);

    // 3. Si no tiene SOL, intentar airdrop
    if (balance < 0.01 * LAMPORTS_PER_SOL) {
      logTx('info', 'Solicitando SOL...');
      await tryAirdrop(admin.publicKey, 2);
      balance = await connection.getBalance(admin.publicKey);
    }

    if (balance < 0.01 * LAMPORTS_PER_SOL) {
      return res.status(200).json({
        success: false,
        needsSol: true,
        wallet: admin.publicKey.toBase58(),
        solBalance: balance / LAMPORTS_PER_SOL,
        message: 'Necesitas SOL. Pide en el faucet manual y luego haz clic en "Verificar Balance".',
      });
    }

    // 4. Crear USDC
    if (!serverState.usdcMint) {
      logTx('info', 'Creando USDC mint...');
      const usdcMint = await createMint(connection, admin, admin.publicKey, null, 6);
      serverState.usdcMint = usdcMint;
      logTx('tx', `USDC Mint: ${usdcMint.toBase58()}`);
      saveServerState(); // Persistir usdcMint

      const adminTokenAccount = await getOrCreateAssociatedTokenAccount(
        connection, admin, usdcMint, admin.publicKey
      );

      const mintSig = await mintTo(
        connection, admin, usdcMint, adminTokenAccount.address, admin, 10000_000000
      );
      logTx('tx', `10,000 USDC minteados`, mintSig);
    }

    const adminAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, admin.publicKey
    );
    const tokenBalance = await connection.getTokenAccountBalance(adminAta.address);
    balance = await connection.getBalance(admin.publicKey);

    res.json({
      success: true,
      adminWallet: admin.publicKey.toBase58(),
      adminSOL: balance / LAMPORTS_PER_SOL,
      usdcMint: serverState.usdcMint.toBase58(),
      usdcBalance: tokenBalance.value.uiAmount,
      tokenAccount: adminAta.address.toBase58(),
    });
  } catch (err) {
    logTx('err', `Error en setup: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Crear un bote (escrow simulado)
// ═══════════════════════════════════════════
app.post('/api/bote/crear', async (req, res) => {
  try {
    const { nombre, depositoUsdc, multaPct, currency } = req.body;
    const admin = serverState.adminWallet;
    if (!admin) return res.status(400).json({ error: 'Ejecuta /api/setup primero' });

    // currency: 'SOL' o 'USDC' (por defecto USDC)
    const cur = (currency || 'USDC').toUpperCase();

    logTx('info', `Creando bote: "${nombre}" · $${depositoUsdc} ${cur} · multa ${multaPct}%`);

    // Crear una wallet para la "bóveda" del bote
    const boveda = Keypair.generate();

    // Enviar SOL a la bóveda para rent (desde el admin)
    const fundSig = await sendAndConfirmTransaction(
      connection,
      new Transaction().add(
        SystemProgram.transfer({
          fromPubkey: admin.publicKey,
          toPubkey: boveda.publicKey,
          lamports: 0.05 * LAMPORTS_PER_SOL,
        })
      ),
      [admin]
    );

    let bovedaTokenAccountAddr = null;
    if (cur === 'USDC') {
      // Solo crear cuenta USDC si la moneda del bote es USDC
      if (!serverState.usdcMint) {
        return res.status(400).json({ error: 'USDC mint no configurado. Ejecuta /api/setup/usdc primero.' });
      }
      const bovedaTokenAccount = await getOrCreateAssociatedTokenAccount(
        connection, admin, serverState.usdcMint, boveda.publicKey
      );
      bovedaTokenAccountAddr = bovedaTokenAccount.address.toBase58();
    }
    logTx('tx', `Bóveda ${cur} creada: ${boveda.publicKey.toBase58()}`, fundSig);

    const bote = {
      id: serverState.botes.length + 1,
      nombre,
      depositoUsdc: Number(depositoUsdc),
      multaPct: Number(multaPct),
      currency: cur,
      boveda: boveda,
      bovedaPublicKey: boveda.publicKey.toBase58(),
      bovedaTokenAccount: bovedaTokenAccountAddr,
      estado: 'Abierto',
      miembros: [],
      createdAt: new Date().toISOString(),
    };

    serverState.botes.push(bote);
    saveBotes(); // Persistir en disco

    res.json({
      success: true,
      boteId: bote.id,
      nombre: bote.nombre,
      boveda: bote.bovedaPublicKey,
      bovedaTokenAccount: bote.bovedaTokenAccount,
    });
  } catch (err) {
    logTx('err', `Error creando bote: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Simular depósito de un amigo
// ═══════════════════════════════════════════
app.post('/api/bote/:id/depositar', async (req, res) => {
  try {
    const boteId = Number(req.params.id);
    const bote = serverState.botes.find(b => b.id === boteId);
    if (!bote) return res.status(404).json({ error: 'Bote no encontrado' });
    if (bote.estado !== 'Abierto') return res.status(400).json({ error: 'Bote cerrado' });

    const admin = serverState.adminWallet;
    const nombre = req.body.nombre || `Amigo ${bote.miembros.length + 1}`;

    logTx('info', `${nombre} depositando $${bote.depositoUsdc} USDC en "${bote.nombre}"...`);

    // Crear wallet para este "amigo"
    const amigo = Keypair.generate();

    // El admin le manda SOL para gas
    const transferSig = await sendAndConfirmTransaction(
      connection,
      new Transaction().add(
        SystemProgram.transfer({
          fromPubkey: admin.publicKey,
          toPubkey: amigo.publicKey,
          lamports: 0.01 * LAMPORTS_PER_SOL,
        })
      ),
      [admin]
    );

    // Crear cuenta USDC para el amigo
    const amigoTokenAccount = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, amigo.publicKey
    );

    // Admin le manda USDC al amigo (simula que el amigo ya tiene USDC)
    const adminAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, admin.publicKey
    );
    await splTransfer(
      connection, admin, adminAta.address, amigoTokenAccount.address,
      admin, bote.depositoUsdc * 1_000_000
    );

    // El amigo deposita en la bóveda
    const depositSig = await splTransfer(
      connection, amigo, amigoTokenAccount.address,
      new PublicKey(bote.bovedaTokenAccount),
      amigo, bote.depositoUsdc * 1_000_000
    );
    logTx('tx', `${nombre} depositó $${bote.depositoUsdc} USDC`, depositSig);

    // Verificar balance de la bóveda
    const bovedaBalance = await connection.getTokenAccountBalance(new PublicKey(bote.bovedaTokenAccount));

    bote.miembros.push({
      nombre,
      wallet: amigo.publicKey.toBase58(),
      keypair: amigo,
      tokenAccount: amigoTokenAccount.address.toBase58(),
      depositoUsdc: bote.depositoUsdc,
      checkIn: false,
      cancelo: false,
      depositTx: depositSig,
    });
    saveBotes(); // Persistir en disco

    res.json({
      success: true,
      nombre,
      wallet: amigo.publicKey.toBase58(),
      depositTx: depositSig,
      explorerUrl: `https://explorer.solana.com/tx/${depositSig}?cluster=devnet`,
      bovedaBalance: bovedaBalance.value.uiAmount,
      totalMiembros: bote.miembros.length,
    });
  } catch (err) {
    logTx('err', `Error en depósito: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Check-in de un miembro
// ═══════════════════════════════════════════
app.post('/api/bote/:id/checkin/:wallet', async (req, res) => {
  const bote = serverState.botes.find(b => b.id === Number(req.params.id));
  if (!bote) return res.status(404).json({ error: 'Bote no encontrado' });

  const miembro = bote.miembros.find(m => m.wallet === req.params.wallet);
  if (!miembro) return res.status(404).json({ error: 'Miembro no encontrado' });

  miembro.checkIn = true;
  logTx('info', `${miembro.nombre} hizo check-in en "${bote.nombre}"`);
  saveBotes(); // Persistir en disco
  res.json({ success: true, nombre: miembro.nombre, checkIn: true });
});

// ═══════════════════════════════════════════
//  API: Marcar cancelación
// ═══════════════════════════════════════════
app.post('/api/bote/:id/cancelar/:wallet', async (req, res) => {
  const bote = serverState.botes.find(b => b.id === Number(req.params.id));
  if (!bote) return res.status(404).json({ error: 'Bote no encontrado' });

  const miembro = bote.miembros.find(m => m.wallet === req.params.wallet);
  if (!miembro) return res.status(404).json({ error: 'Miembro no encontrado' });

  miembro.cancelo = true;
  const multa = miembro.depositoUsdc * bote.multaPct / 100;
  logTx('warn', `${miembro.nombre} canceló · Multa: $${multa} USDC`);
  saveBotes(); // Persistir en disco
  res.json({ success: true, nombre: miembro.nombre, cancelo: true, multa });
});

// ═══════════════════════════════════════════
//  API: Liquidar bote (redistribuir USDC real)
// ═══════════════════════════════════════════
app.post('/api/bote/:id/liquidar', async (req, res) => {
  try {
    const bote = serverState.botes.find(b => b.id === Number(req.params.id));
    if (!bote) return res.status(404).json({ error: 'Bote no encontrado' });

    const admin = serverState.adminWallet;
    const asistentes = bote.miembros.filter(m => !m.cancelo);
    const cancelados = bote.miembros.filter(m => m.cancelo);

    const totalMultas = cancelados.reduce((s, m) => s + m.depositoUsdc * bote.multaPct / 100, 0);
    const bonoPorPersona = asistentes.length > 0 ? totalMultas / asistentes.length : 0;

    logTx('info', `Liquidando "${bote.nombre}": ${asistentes.length} asistentes, ${cancelados.length} cancelados`);
    logTx('info', `Multas totales: $${totalMultas} → Bono: $${bonoPorPersona.toFixed(2)} c/u`);

    const pagos = [];

    // Transferir USDC desde la bóveda a cada asistente
    for (const m of asistentes) {
      const pago = m.depositoUsdc + bonoPorPersona;
      const pagoLamports = Math.round(pago * 1_000_000);

      try {
        const sig = await splTransfer(
          connection,
          bote.boveda,
          new PublicKey(bote.bovedaTokenAccount),
          new PublicKey(m.tokenAccount),
          bote.boveda,
          pagoLamports
        );
        logTx('tx', `💸 $${pago.toFixed(2)} USDC → ${m.nombre}`, sig);
        pagos.push({
          nombre: m.nombre,
          wallet: m.wallet,
          pago: pago,
          tx: sig,
          explorer: `https://explorer.solana.com/tx/${sig}?cluster=devnet`,
        });
      } catch (err) {
        logTx('err', `Error pagando a ${m.nombre}: ${err.message}`);
      }
    }

    bote.estado = 'Liquidado';
    saveBotes(); // Persistir en disco
    logTx('tx', `✅ Bote "${bote.nombre}" liquidado exitosamente`);

    res.json({ success: true, pagos, totalMultas, bonoPorPersona });
  } catch (err) {
    logTx('err', `Error liquidando: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Ver estado completo
// ═══════════════════════════════════════════
app.get('/api/botes', (req, res) => {
  res.json(serverState.botes.map(b => ({
    id: b.id,
    nombre: b.nombre,
    depositoUsdc: b.depositoUsdc,
    multaPct: b.multaPct,
    boveda: b.bovedaPublicKey,
    estado: b.estado,
    miembros: b.miembros.map(m => ({
      nombre: m.nombre,
      wallet: m.wallet,
      depositoUsdc: m.depositoUsdc,
      checkIn: m.checkIn,
      cancelo: m.cancelo,
      depositTx: m.depositTx,
    })),
  })));
});

app.get('/api/log', (req, res) => {
  res.json(serverState.txLog.slice(-50));
});

// ═══════════════════════════════════════════
//  API: Explorer — wallets y transacciones
// ═══════════════════════════════════════════
app.get('/api/explorer', (req, res) => {
  const wallets = [];
  const txs = [];

  if (serverState.adminWallet) {
    wallets.push({
      label: '🔑 Admin (Organizador)',
      address: serverState.adminWallet.publicKey.toBase58(),
      explorerUrl: `https://explorer.solana.com/address/${serverState.adminWallet.publicKey.toBase58()}?cluster=devnet`,
    });
  }

  if (serverState.usdcMint) {
    wallets.push({
      label: '🪙 USDC Mint (Token)',
      address: serverState.usdcMint.toBase58(),
      explorerUrl: `https://explorer.solana.com/address/${serverState.usdcMint.toBase58()}?cluster=devnet`,
    });
  }

  serverState.botes.forEach(b => {
    wallets.push({
      label: `🏦 Bóveda: ${b.nombre}`,
      address: b.bovedaPublicKey,
      explorerUrl: `https://explorer.solana.com/address/${b.bovedaPublicKey}?cluster=devnet`,
    });
    b.miembros.forEach(m => {
      wallets.push({
        label: `👤 ${m.nombre}`,
        address: m.wallet,
        explorerUrl: `https://explorer.solana.com/address/${m.wallet}?cluster=devnet`,
      });
    });
  });

  serverState.txLog.filter(t => t.txHash).forEach(t => {
    txs.push({
      message: t.message,
      txHash: t.txHash,
      time: t.time,
      explorerUrl: t.explorer,
    });
  });

  res.json({ wallets, txs });
});

// Helper compartido para transferencias reales desde el vault al usuario
async function sendSolFromVault({ toAddress, lamports, reason, label }) {
  const admin = serverState.adminWallet;
  if (!admin) {
    return { status: 400, body: { error: 'Vault wallet no inicializada' } };
  }
  const amountLamports = Math.round(Number(lamports));
  if (!toAddress || !Number.isFinite(amountLamports) || amountLamports <= 0) {
    return { status: 400, body: { error: 'Parámetros inválidos: toAddress y lamports > 0 requeridos' } };
  }

  let toPubkey;
  try {
    toPubkey = new PublicKey(toAddress);
  } catch (_) {
    return { status: 400, body: { error: 'Dirección Solana inválida' } };
  }

  const vaultBalance = await connection.getBalance(admin.publicKey);
  if (vaultBalance < amountLamports + 5000) {
    return {
      status: 400,
      body: {
        error: 'Fondos insuficientes en el vault para completar la transferencia',
        vaultBalance: vaultBalance / LAMPORTS_PER_SOL,
        requested: amountLamports / LAMPORTS_PER_SOL,
      },
    };
  }

  const amountSOL = amountLamports / LAMPORTS_PER_SOL;
  logTx('info', `${label}: ${amountSOL} SOL → ${toAddress.slice(0, 8)}... (${reason || 'Pernil'})`);

  const tx = new Transaction().add(
    SystemProgram.transfer({
      fromPubkey: admin.publicKey,
      toPubkey,
      lamports: amountLamports,
    })
  );

  const signature = await sendAndConfirmTransaction(connection, tx, [admin]);
  logTx('tx', `💸 ${label}: ${amountSOL} SOL → ${toAddress.slice(0, 8)}...`, signature);

  const newVaultBalance = await connection.getBalance(admin.publicKey);
  return {
    status: 200,
    body: {
      success: true,
      signature,
      explorer: `https://explorer.solana.com/tx/${signature}?cluster=devnet`,
      amountSOL,
      refundedSOL: amountSOL,
      vaultBalance: newVaultBalance / LAMPORTS_PER_SOL,
    },
  };
}

// ═══════════════════════════════════════════
//  API: Refund — Devolver SOL desde vault al usuario (cancelación o gasto)
// ═══════════════════════════════════════════
app.post('/api/vault/refund', async (req, res) => {
  try {
    const { toAddress, lamports, reason } = req.body;
    const out = await sendSolFromVault({
      toAddress,
      lamports,
      reason: reason || 'cancelación',
      label: 'Reembolso',
    });
    res.status(out.status).json(out.body);
  } catch (err) {
    logTx('err', `Error en reembolso: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Settle — Liquidación final del bote desde el vault
// ═══════════════════════════════════════════
app.post('/api/vault/settle', async (req, res) => {
  try {
    const { toAddress, lamports, groupName } = req.body;
    const out = await sendSolFromVault({
      toAddress,
      lamports,
      reason: groupName ? `Liquidación de ${groupName}` : 'Liquidación de bote',
      label: 'Liquidación',
    });
    res.status(out.status).json(out.body);
  } catch (err) {
    logTx('err', `Error en liquidación: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Registrar metadatos de depósito Phantom en el log del vault
// ═══════════════════════════════════════════
app.post('/api/vault/record-deposit', (req, res) => {
  const { fromAddress, solAmount, groupName, signature } = req.body || {};
  if (!signature) return res.status(400).json({ error: 'Falta signature' });
  const shortFrom = typeof fromAddress === 'string' && fromAddress.length >= 8
    ? `${fromAddress.slice(0, 6)}...`
    : 'Wallet';
  logTx('tx', `💰 Depósito ${solAmount || ''} SOL (${groupName || 'bote'}) desde ${shortFrom}`, signature);
  res.json({ success: true });
});

// ═══════════════════════════════════════════
//  API: Mintear USDC de prueba a una wallet (solo Devnet)
//  Útil para que los usuarios puedan probar depósitos USDC.
// ═══════════════════════════════════════════
app.post('/api/mint-test-usdc', async (req, res) => {
  try {
    const { toAddress, amount } = req.body;
    const admin = serverState.adminWallet;
    if (!admin) return res.status(400).json({ error: 'Admin wallet no inicializada' });
    if (!serverState.usdcMint) return res.status(400).json({ error: 'USDC mint no configurado' });
    if (!toAddress) return res.status(400).json({ error: 'Falta toAddress' });

    const usdcAmount = Number(amount) || 100; // por defecto 100 USDC
    const toPubkey = new PublicKey(toAddress);

    // Crear o obtener la cuenta de token USDC para el destinatario
    const toAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, toPubkey
    );

    // Mintear USDC (el admin es mint authority)
    const sig = await mintTo(
      connection, admin, serverState.usdcMint,
      toAta.address, admin, usdcAmount * 1_000_000
    );

    logTx('tx', `🪙 Minteados ${usdcAmount} USDC de prueba → ${toAddress.slice(0, 8)}...`, sig);

    res.json({
      success: true,
      amount: usdcAmount,
      toAddress,
      tokenAccount: toAta.address.toBase58(),
      signature: sig,
      explorer: `https://explorer.solana.com/tx/${sig}?cluster=devnet`,
    });
  } catch (err) {
    logTx('err', `Error minteando USDC: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Info del vault (para visualizar en la app)
// ═══════════════════════════════════════════
app.get('/api/vault/info', async (req, res) => {
  try {
    const admin = serverState.adminWallet;
    if (!admin) return res.json({ exists: false, address: null });

    const balance = await connection.getBalance(admin.publicKey);

    // Balance USDC del vault (si hay mint configurado)
    let usdcBalance = 0;
    if (serverState.usdcMint) {
      try {
        const ata = await getOrCreateAssociatedTokenAccount(
          connection, admin, serverState.usdcMint, admin.publicKey
        );
        const tokenBal = await connection.getTokenAccountBalance(ata.address);
        usdcBalance = tokenBal.value.uiAmount || 0;
      } catch (_) {}
    }

    const localBySig = new Map();
    for (const t of serverState.txLog) {
      if (t.txHash) localBySig.set(t.txHash, t);
    }

    let chainSigs = [];
    try {
      chainSigs = await connection.getSignaturesForAddress(admin.publicKey, { limit: 10 });
    } catch (_) {}

    const seen = new Set();
    const recentTxs = [];
    for (const s of chainSigs) {
      seen.add(s.signature);
      const local = localBySig.get(s.signature);
      recentTxs.push({
        message: local ? local.message : `TX on-chain ${s.signature.slice(0, 8)}…${s.err ? ' (error)' : ''}`,
        txHash: s.signature,
        explorer: `https://explorer.solana.com/tx/${s.signature}?cluster=devnet`,
        time: s.blockTime ? new Date(s.blockTime * 1000).toISOString() : (local?.time || ''),
      });
    }
    for (const t of serverState.txLog.filter(t => t.txHash && !seen.has(t.txHash)).slice(-10).reverse()) {
      recentTxs.push({
        message: t.message,
        txHash: t.txHash,
        explorer: t.explorer,
        time: t.time,
      });
    }

    res.json({
      exists: true,
      address: admin.publicKey.toBase58(),
      balanceSOL: balance / LAMPORTS_PER_SOL,
      balanceLamports: balance,
      usdcBalance,
      usdcMint: serverState.usdcMint ? serverState.usdcMint.toBase58() : null,
      explorerUrl: `https://explorer.solana.com/address/${admin.publicKey.toBase58()}?cluster=devnet`,
      cluster: 'devnet',
      recentTxs: recentTxs.slice(0, 15),
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Info USDC del vault (para transfers SPL desde el frontend)
// ═══════════════════════════════════════════
app.get('/api/vault/usdc-info', async (req, res) => {
  try {
    const admin = serverState.adminWallet;
    if (!admin) return res.json({ usdcMint: null, vaultAddress: null });

    let usdcBalance = 0;
    let tokenAccount = null;
    if (serverState.usdcMint) {
      try {
        const ata = await getOrCreateAssociatedTokenAccount(
          connection, admin, serverState.usdcMint, admin.publicKey
        );
        const tokenBal = await connection.getTokenAccountBalance(ata.address);
        usdcBalance = tokenBal.value.uiAmount || 0;
        tokenAccount = ata.address.toBase58();
      } catch (_) {}
    }

    res.json({
      usdcMint: serverState.usdcMint ? serverState.usdcMint.toBase58() : null,
      vaultAddress: admin.publicKey.toBase58(),
      tokenAccount,
      usdcBalance,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Refund USDC — Devolver USDC desde vault al usuario
// ═══════════════════════════════════════════
app.post('/api/vault/refund-usdc', async (req, res) => {
  try {
    const { toAddress, usdcAmount, reason } = req.body;
    const admin = serverState.adminWallet;
    if (!admin) return res.status(400).json({ error: 'Vault wallet no inicializada' });
    if (!serverState.usdcMint) return res.status(400).json({ error: 'USDC mint no configurado. Ejecuta /api/setup/usdc primero.' });
    if (!toAddress || !Number.isFinite(Number(usdcAmount)) || Number(usdcAmount) <= 0) {
      return res.status(400).json({ error: 'Parámetros inválidos: toAddress y usdcAmount > 0 requeridos' });
    }

    let toPubkey;
    try { toPubkey = new PublicKey(toAddress); } catch (_) {
      return res.status(400).json({ error: 'Dirección Solana inválida' });
    }

    const amount = Math.round(Number(usdcAmount) * 1_000_000); // 6 decimales

    // Obtener ATA del vault
    const vaultAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, admin.publicKey
    );

    // Verificar balance
    const vaultBal = await connection.getTokenAccountBalance(vaultAta.address);
    if ((vaultBal.value.uiAmount || 0) < Number(usdcAmount)) {
      return res.status(400).json({
        error: 'Fondos USDC insuficientes en el vault',
        vaultUSDC: vaultBal.value.uiAmount || 0,
        requested: Number(usdcAmount),
      });
    }

    // Obtener o crear ATA del destinatario
    const toAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, toPubkey
    );

    logTx('info', `Reembolso USDC: ${usdcAmount} USDC → ${toAddress.slice(0, 8)}... (${reason || 'cancelación'})`);

    const sig = await splTransfer(
      connection, admin, vaultAta.address, toAta.address, admin, amount
    );

    logTx('tx', `💸 Reembolso USDC: ${usdcAmount} USDC → ${toAddress.slice(0, 8)}...`, sig);

    const newBal = await connection.getTokenAccountBalance(vaultAta.address);
    res.json({
      success: true,
      signature: sig,
      explorer: `https://explorer.solana.com/tx/${sig}?cluster=devnet`,
      refundedUSDC: Number(usdcAmount),
      vaultBalance: newBal.value.uiAmount || 0,
    });
  } catch (err) {
    logTx('err', `Error en reembolso USDC: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Settle USDC — Liquidación final en USDC
// ═══════════════════════════════════════════
app.post('/api/vault/settle-usdc', async (req, res) => {
  try {
    const { toAddress, usdcAmount, groupName } = req.body;
    const admin = serverState.adminWallet;
    if (!admin) return res.status(400).json({ error: 'Vault wallet no inicializada' });
    if (!serverState.usdcMint) return res.status(400).json({ error: 'USDC mint no configurado' });
    if (!toAddress || !Number.isFinite(Number(usdcAmount)) || Number(usdcAmount) <= 0) {
      return res.status(400).json({ error: 'Parámetros inválidos' });
    }

    let toPubkey;
    try { toPubkey = new PublicKey(toAddress); } catch (_) {
      return res.status(400).json({ error: 'Dirección Solana inválida' });
    }

    const amount = Math.round(Number(usdcAmount) * 1_000_000);

    const vaultAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, admin.publicKey
    );

    const vaultBal = await connection.getTokenAccountBalance(vaultAta.address);
    if ((vaultBal.value.uiAmount || 0) < Number(usdcAmount)) {
      return res.status(400).json({
        error: 'Fondos USDC insuficientes para liquidar',
        vaultUSDC: vaultBal.value.uiAmount || 0,
        requested: Number(usdcAmount),
      });
    }

    const toAta = await getOrCreateAssociatedTokenAccount(
      connection, admin, serverState.usdcMint, toPubkey
    );

    const label = groupName ? `Liquidación de ${groupName}` : 'Liquidación de bote';
    logTx('info', `${label}: ${usdcAmount} USDC → ${toAddress.slice(0, 8)}...`);

    const sig = await splTransfer(
      connection, admin, vaultAta.address, toAta.address, admin, amount
    );

    logTx('tx', `💸 ${label}: ${usdcAmount} USDC → ${toAddress.slice(0, 8)}...`, sig);

    const newBal = await connection.getTokenAccountBalance(vaultAta.address);
    res.json({
      success: true,
      signature: sig,
      explorer: `https://explorer.solana.com/tx/${sig}?cluster=devnet`,
      refundedUSDC: Number(usdcAmount),
      vaultBalance: newBal.value.uiAmount || 0,
    });
  } catch (err) {
    logTx('err', `Error en liquidación USDC: ${err.message}`);
    res.status(500).json({ error: err.message });
  }
});

// ═══════════════════════════════════════════
//  API: Verificar balance real de la bóveda
// ═══════════════════════════════════════════
app.get('/api/bote/:id/balance', async (req, res) => {
  try {
    const bote = serverState.botes.find(b => b.id === Number(req.params.id));
    if (!bote) return res.status(404).json({ error: 'Bote no encontrado' });

    const cur = bote.currency || 'USDC';
    if (cur === 'SOL') {
      // Bote en SOL nativo — leer balance SOL de la bóveda
      const lamports = await connection.getBalance(new PublicKey(bote.bovedaPublicKey));
      const solBal = lamports / LAMPORTS_PER_SOL;
      res.json({
        boveda: bote.bovedaPublicKey,
        currency: 'SOL',
        solBalance: solBal,
        usdcBalance: null,
        rawAmount: lamports.toString(),
      });
    } else {
      // Bote en USDC — leer balance del token account
      if (!bote.bovedaTokenAccount) {
        return res.status(400).json({ error: 'Este bote no tiene cuenta USDC.' });
      }
      const balance = await connection.getTokenAccountBalance(new PublicKey(bote.bovedaTokenAccount));
      res.json({
        boveda: bote.bovedaPublicKey,
        currency: 'USDC',
        solBalance: null,
        usdcBalance: balance.value.uiAmount,
        rawAmount: balance.value.amount,
      });
    }
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// TX Log helper
function logTx(type, message, txHash = null) {
  const entry = {
    type,
    message,
    txHash,
    explorer: txHash ? `https://explorer.solana.com/tx/${txHash}?cluster=devnet` : null,
    time: new Date().toISOString(),
  };
  serverState.txLog.push(entry);
  const icon = { tx: '✅', info: 'ℹ️', warn: '⚠️', err: '❌' }[type] || '•';
  console.log(`${icon} [${type.toUpperCase()}] ${message}`);
}

// ═══════════════════════════════════════════
//  LULO YIELD INTEGRATION
//  En Devnet: simulación con mismas tasas.
//  En Mainnet: llamadas reales a api.lulo.fi
// ═══════════════════════════════════════════

const LULO_API_KEY = process.env.LULO_API_KEY || '';
const LULO_BASE_URL = process.env.LULO_BASE_URL || 'https://api.lulo.fi';
const IS_MAINNET = (process.env.SOLANA_CLUSTER || 'devnet') === 'mainnet-beta';

// Estado de yield por bote (simulado en Devnet, real en Mainnet)
const yieldState = {};

function getYieldState(boteId) {
  if (!yieldState[boteId]) {
    yieldState[boteId] = {
      depositedInLulo: 0,       // USDC depositados en Lulo
      yieldEarned: 0,            // rendimiento acumulado
      currentApy: 0.065,         // APY actual (6.5% default Lulo)
      depositedAt: null,         // timestamp del depósito
      lastYieldCalc: null,       // último cálculo de yield
      protocol: 'Lulo',          // protocolo activo
      status: 'idle',            // idle | deposited | withdrawn
    };
  }
  return yieldState[boteId];
}

// Calcula yield simulado basado en tiempo transcurrido
function calculateSimulatedYield(state) {
  if (state.status !== 'deposited' || !state.lastYieldCalc) return;
  const now = Date.now();
  const elapsedMs = now - state.lastYieldCalc;
  const elapsedDays = elapsedMs / (1000 * 60 * 60 * 24);
  const dailyRate = state.currentApy / 365;
  state.yieldEarned += state.depositedInLulo * dailyRate * elapsedDays;
  state.lastYieldCalc = now;
}

// ── Depositar fondos de un bote en Lulo ──
app.post('/api/lulo/deposit', requireAdmin, async (req, res) => {
  try {
    const { boteId, amount } = req.body;
    if (!boteId) return res.status(400).json({ error: 'boteId requerido' });

    const usdcAmount = Number(amount) || 0;
    if (usdcAmount <= 0) return res.status(400).json({ error: 'amount debe ser > 0' });

    const state = getYieldState(boteId);

    if (IS_MAINNET && LULO_API_KEY) {
      if (!serverState.adminWallet) return res.status(503).json({ error: 'Wallet del servidor no configurada' });
      // ── MAINNET: Llamada real a Lulo API ──
      const depositResp = await fetch(`${LULO_BASE_URL}/v1/generate.transactions.deposit?priorityFee=50000`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': LULO_API_KEY,
        },
        body: JSON.stringify({
          owner: serverState.adminWallet.publicKey.toString(),
          mintAddress: 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v', // USDC Mainnet
          depositType: 'protected',
          amount: Math.round(usdcAmount * 1_000_000), // 6 decimales
        }),
      });

      if (!depositResp.ok) {
        const err = await depositResp.text();
        return res.status(500).json({ error: 'Error Lulo API: ' + err });
      }

      const txData = await depositResp.json();

      // Firmar y enviar la transacción generada por Lulo
      if (txData.transaction) {
        const txBuf = Buffer.from(txData.transaction, 'base64');
        const tx = Transaction.from(txBuf);
        tx.sign(serverState.adminWallet);
        const sig = await connection.sendRawTransaction(tx.serialize());
        await connection.confirmTransaction(sig, 'confirmed');

        state.depositedInLulo += usdcAmount;
        state.depositedAt = Date.now();
        state.lastYieldCalc = Date.now();
        state.status = 'deposited';

        logTx('tx', `🏦 Depositados ${usdcAmount} USDC en Lulo (bote: ${boteId})`, sig);
        return res.json({
          success: true,
          deposited: usdcAmount,
          signature: sig,
          protocol: 'Lulo (Protected)',
          message: `${usdcAmount} USDC invertidos en Lulo generando rendimiento`,
        });
      }
    }

    // ── DEVNET: Simulación de depósito en Lulo ──
    state.depositedInLulo += usdcAmount;
    state.depositedAt = Date.now();
    state.lastYieldCalc = Date.now();
    state.status = 'deposited';
    state.currentApy = 0.065; // 6.5% APY como Lulo real

    logTx('info', `🏦 [SIM] Depositados ${usdcAmount} USDC en Lulo simulado (bote: ${boteId})`);

    res.json({
      success: true,
      deposited: usdcAmount,
      protocol: 'Lulo (Simulado - Devnet)',
      apy: state.currentApy,
      message: `${usdcAmount} USDC invertidos en Lulo (simulado). APY: ${(state.currentApy * 100).toFixed(1)}%`,
      simulated: true,
    });
  } catch (e) {
    console.error('Error en /api/lulo/deposit:', e);
    res.status(500).json({ error: e.message });
  }
});

// ── Consultar balance + yield de un bote en Lulo ──
app.get('/api/lulo/balance/:boteId', async (req, res) => {
  try {
    const { boteId } = req.params;
    const state = getYieldState(boteId);

    if (IS_MAINNET && LULO_API_KEY && serverState.adminWallet) {
      // ── MAINNET: Consultar cuenta real en Lulo ──
      const accResp = await fetch(`${LULO_BASE_URL}/v1/account/${serverState.adminWallet.publicKey.toString()}`, {
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': LULO_API_KEY,
        },
      });

      if (accResp.ok) {
        const accData = await accResp.json();
        return res.json({
          success: true,
          deposited: (accData.totalDeposited || 0) / 1_000_000,
          yieldEarned: (accData.totalInterestEarned || 0) / 1_000_000,
          currentApy: accData.currentApy || 0,
          totalBalance: ((accData.totalDeposited || 0) + (accData.totalInterestEarned || 0)) / 1_000_000,
          positions: accData.positions || [],
          protocol: 'Lulo',
          simulated: false,
        });
      }
    }

    // ── DEVNET: Calcular yield simulado ──
    calculateSimulatedYield(state);

    const totalBalance = state.depositedInLulo + state.yieldEarned;
    const elapsedHours = state.depositedAt 
      ? (Date.now() - state.depositedAt) / (1000 * 60 * 60) 
      : 0;

    res.json({
      success: true,
      deposited: state.depositedInLulo,
      yieldEarned: Math.round(state.yieldEarned * 1_000_000) / 1_000_000, // 6 decimales
      currentApy: state.currentApy,
      totalBalance: Math.round(totalBalance * 1_000_000) / 1_000_000,
      protocol: state.protocol,
      status: state.status,
      hoursActive: Math.round(elapsedHours * 100) / 100,
      simulated: true,
    });
  } catch (e) {
    console.error('Error en /api/lulo/balance:', e);
    res.status(500).json({ error: e.message });
  }
});

// ── Retirar fondos de Lulo (al liquidar bote) ──
app.post('/api/lulo/withdraw', requireAdmin, async (req, res) => {
  try {
    const { boteId } = req.body;
    if (!boteId) return res.status(400).json({ error: 'boteId requerido' });

    const state = getYieldState(boteId);
    if (state.status !== 'deposited' || state.depositedInLulo === 0) {
      return res.status(400).json({ error: 'No hay fondos depositados en Lulo para este bote' });
    }

    // Calcular yield final
    calculateSimulatedYield(state);
    const totalToWithdraw = state.depositedInLulo + state.yieldEarned;
    const yieldAmount = state.yieldEarned;

    if (IS_MAINNET && LULO_API_KEY) {
      if (!serverState.adminWallet) return res.status(503).json({ error: 'Wallet del servidor no configurada' });
      // ── MAINNET: Retiro real de Lulo ──
      const withdrawResp = await fetch(`${LULO_BASE_URL}/v1/generate.transactions.withdraw`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': LULO_API_KEY,
        },
        body: JSON.stringify({
          owner: serverState.adminWallet.publicKey.toString(),
          mintAddress: 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v',
          withdrawType: 'protected',
          amount: Math.round(totalToWithdraw * 1_000_000),
        }),
      });

      if (!withdrawResp.ok) {
        const err = await withdrawResp.text();
        return res.status(500).json({ error: 'Error Lulo API: ' + err });
      }

      const txData = await withdrawResp.json();
      if (txData.transaction) {
        const txBuf = Buffer.from(txData.transaction, 'base64');
        const tx = Transaction.from(txBuf);
        tx.sign(serverState.adminWallet);
        const sig = await connection.sendRawTransaction(tx.serialize());
        await connection.confirmTransaction(sig, 'confirmed');

        const withdrawn = totalToWithdraw;
        state.depositedInLulo = 0;
        state.yieldEarned = 0;
        state.status = 'withdrawn';

        logTx('tx', `💰 Retirados ${withdrawn.toFixed(2)} USDC de Lulo (bote: ${boteId})`, sig);
        return res.json({
          success: true,
          withdrawn,
          yieldEarned: yieldAmount,
          signature: sig,
          protocol: 'Lulo',
        });
      }
    }

    // ── DEVNET: Simulación de retiro ──
    const withdrawn = totalToWithdraw;

    state.depositedInLulo = 0;
    state.yieldEarned = 0;
    state.status = 'withdrawn';

    logTx('info', `💰 [SIM] Retirados ${withdrawn.toFixed(4)} USDC de Lulo (yield: ${yieldAmount.toFixed(4)} USDC, bote: ${boteId})`);

    res.json({
      success: true,
      withdrawn: Math.round(withdrawn * 1_000_000) / 1_000_000,
      capital: Math.round((withdrawn - yieldAmount) * 1_000_000) / 1_000_000,
      yieldEarned: Math.round(yieldAmount * 1_000_000) / 1_000_000,
      protocol: 'Lulo (Simulado)',
      simulated: true,
      message: `Retirados ${withdrawn.toFixed(2)} USDC (capital + ${yieldAmount.toFixed(4)} de rendimiento)`,
    });
  } catch (e) {
    console.error('Error en /api/lulo/withdraw:', e);
    res.status(500).json({ error: e.message });
  }
});

// ── Cambiar protocolo/estrategia de yield ──
app.post('/api/lulo/strategy', requireAdmin, (req, res) => {
  const { boteId, protocol } = req.body;
  if (!boteId) return res.status(400).json({ error: 'boteId requerido' });

  const state = getYieldState(boteId);
  
  // Calcular yield acumulado antes de cambiar
  calculateSimulatedYield(state);

  const strategies = {
    'Lulo': { apy: 0.065, name: 'Lulo (Protected)' },
    'Kamino': { apy: 0.078, name: 'Kamino Lending' },
    'MarginFi': { apy: 0.055, name: 'MarginFi' },
    'Drift': { apy: 0.072, name: 'Drift Protocol' },
  };

  const selected = strategies[protocol] || strategies['Lulo'];
  state.currentApy = selected.apy;
  state.protocol = protocol || 'Lulo';
  state.lastYieldCalc = Date.now();

  logTx('info', `🔄 Estrategia cambiada a ${selected.name} (${(selected.apy * 100).toFixed(1)}% APY) para bote: ${boteId}`);

  res.json({
    success: true,
    protocol: state.protocol,
    apy: state.currentApy,
    name: selected.name,
    yieldAccumulated: Math.round(state.yieldEarned * 1_000_000) / 1_000_000,
  });
});

// ── Info general de Lulo ──
app.get('/api/lulo/info', (req, res) => {
  res.json({
    available: true,
    protocols: [
      { id: 'Lulo', name: 'Lulo (Protected)', apy: 6.5, risk: 'bajo', description: 'Agregador de yield con protección automática' },
      { id: 'Kamino', name: 'Kamino Lending', apy: 7.8, risk: 'medio', description: 'Protocolo de liquidez optimizado' },
      { id: 'MarginFi', name: 'MarginFi', apy: 5.5, risk: 'bajo', description: 'Lending descentralizado en Solana' },
      { id: 'Drift', name: 'Drift Protocol', apy: 7.2, risk: 'medio', description: 'DEX perpetual con yield en depósitos' },
    ],
    isMainnet: IS_MAINNET,
    hasApiKey: !!LULO_API_KEY,
    luloFee: '10% sobre rendimiento',
    minDeposit: 1, // 1 USDC mínimo
  });
});

// ═══════════════════════════════════════════
//  START SERVER
// ═══════════════════════════════════════════
// Respaldo: un error no capturado se registra, pero no tumba el servicio.
process.on('unhandledRejection', (e) => logTx('err', `Promesa rechazada sin capturar: ${e?.stack || e}`));

const PORT = process.env.PORT || 3456;
api.ready
  .then(() => {
    app.listen(PORT, () => {
      console.log(`\n🚀 Pernil Backend corriendo en http://localhost:${PORT}`);
      console.log(`📡 Solana Devnet: ${RPC_URLS[0]} · almacenamiento: ${api.store.backend}`);
    });
  })
  .catch((e) => {
    console.error('No se pudo iniciar el almacenamiento:', e);
    process.exit(1);
  });
