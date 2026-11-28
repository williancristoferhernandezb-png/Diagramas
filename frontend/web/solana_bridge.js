// SplitYield — Solana Wallet Bridge para Flutter Web
// Todas las funciones retornan JSON strings para fácil parsing en Dart.
// Soporta Phantom, Solflare y wallets compatibles en Solana Devnet.

(function() {
  'use strict';

  const RPC_URLS = [
    'https://api.devnet.solana.com',
  ];
  const DEVNET_RPC = RPC_URLS[0];
  const STORAGE_KEYS = {
    auto: 'sy_wallet_autoconnect',
    provider: 'sy_wallet_provider',
    pubkey: 'sy_wallet_pubkey',
    name: 'sy_wallet_name',
  };

  let _activeProvider = null;
  let _activeProviderName = null;
  const _boundProviders = new WeakSet();

  function json(obj) { return JSON.stringify(obj); }

  // La app Dart fija la URL al arrancar (--dart-define=API_BASE_URL).
  let _backendBaseOverride = '';
  window.solanaSetBackendBase = function(url) {
    _backendBaseOverride = url || '';
  };

  function backendBase() {
    if (_backendBaseOverride) return _backendBaseOverride;
    const host = (typeof window !== 'undefined' && window.location && window.location.hostname)
      ? window.location.hostname
      : 'localhost';
    return 'http://' + host + ':3456';
  }

  function storageGet(k) {
    try { return window.localStorage.getItem(k); } catch (_) { return null; }
  }

  function storageSet(k, v) {
    try { window.localStorage.setItem(k, v); } catch (_) {}
  }

  function storageRemove(k) {
    try { window.localStorage.removeItem(k); } catch (_) {}
  }

  function clearSessionStorage() {
    storageRemove(STORAGE_KEYS.auto);
    storageRemove(STORAGE_KEYS.provider);
    storageRemove(STORAGE_KEYS.pubkey);
    storageRemove(STORAGE_KEYS.name);
  }

  function resolveProvider(preferredName) {
    const pref = (preferredName || '').toLowerCase();
    const phantom = window.phantom?.solana || (window.solana?.isPhantom ? window.solana : null);
    const solflare = window.solflare?.isSolflare ? window.solflare : (window.solana?.isSolflare ? window.solana : null);
    const backpack = window.backpack?.solana || (window.solana?.isBackpack ? window.solana : null);
    const generic = window.solana || null;

    if (pref.includes('solflare') && solflare) return { provider: solflare, name: 'Solflare' };
    if (pref.includes('backpack') && backpack) return { provider: backpack, name: 'Backpack' };
    if (pref.includes('phantom') && phantom) return { provider: phantom, name: 'Phantom' };

    if (_activeProvider && _activeProvider.isConnected) {
      return { provider: _activeProvider, name: _activeProviderName || 'Wallet' };
    }
    if (phantom) return { provider: phantom, name: 'Phantom' };
    if (solflare) return { provider: solflare, name: 'Solflare' };
    if (backpack) return { provider: backpack, name: 'Backpack' };
    if (generic) {
      const name = generic.isPhantom ? 'Phantom' : (generic.isSolflare ? 'Solflare' : 'Solana Wallet');
      return { provider: generic, name };
    }
    return null;
  }

  function bindProviderEvents(provider, name) {
    if (!provider || typeof provider.on !== 'function' || _boundProviders.has(provider)) return;
    _boundProviders.add(provider);

    provider.on('accountChanged', function(newPubkey) {
      const pk = newPubkey ? newPubkey.toString() : null;
      if (pk) {
        storageSet(STORAGE_KEYS.pubkey, pk);
        storageSet(STORAGE_KEYS.provider, name);
      } else {
        clearSessionStorage();
      }
      if (typeof window.onSolanaAccountChanged === 'function') {
        try { window.onSolanaAccountChanged(pk || ''); } catch (_) {}
      }
    });

    provider.on('disconnect', function() {
      clearSessionStorage();
      if (_activeProvider === provider) {
        _activeProvider = null;
        _activeProviderName = null;
      }
      if (typeof window.onSolanaDisconnect === 'function') {
        try { window.onSolanaDisconnect(); } catch (_) {}
      }
    });
  }

  async function rpc(method, params) {
    let lastError = null;
    for (const url of RPC_URLS) {
      try {
        const r = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
        });
        if (!r.ok) {
          lastError = new Error('HTTP ' + r.status);
          continue;
        }
        const data = await r.json();
        if (data && data.error) {
          lastError = new Error(data.error.message || 'RPC error');
          continue;
        }
        return data;
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError || new Error('RPC Devnet no disponible');
  }

  async function postBackend(path, body) {
    const resp = await fetch(backendBase() + path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    const data = await resp.json();
    if (!resp.ok) {
      return { ok: false, error: data.error || 'Error del servidor (' + resp.status + ')', data };
    }
    return { ok: true, data };
  }

  // ─── 1. Detectar wallet (Phantom, Solflare, Backpack, etc.) ───
  window.solanaDetect = function() {
    const wallets = [];
    if (window.phantom?.solana || window.solana?.isPhantom) wallets.push('Phantom');
    if (window.solflare?.isSolflare || window.solana?.isSolflare) wallets.push('Solflare');
    if (window.backpack?.solana || window.solana?.isBackpack) wallets.push('Backpack');
    const resolved = resolveProvider();
    if (!resolved) return json({ found: false, name: null, wallets: [] });
    return json({
      found: true,
      isPhantom: !!resolved.provider.isPhantom,
      isSolflare: !!resolved.provider.isSolflare,
      name: resolved.name,
      wallets: wallets.length ? wallets : [resolved.name],
    });
  };

  // ─── 2. Conectar wallet ───
  window.solanaConnect = async function(preferredName) {
    try {
      const resolved = resolveProvider(preferredName);
      if (!resolved) {
        return json({ connected: false, error: 'No se encontró wallet Solana. Instala Phantom o Solflare.' });
      }
      const { provider, name } = resolved;
      const resp = await provider.connect();
      const pubkey = (resp?.publicKey || provider.publicKey)?.toString();
      if (!pubkey) return json({ connected: false, error: 'No se obtuvo llave pública de la wallet' });

      _activeProvider = provider;
      _activeProviderName = name;
      bindProviderEvents(provider, name);

      storageSet(STORAGE_KEYS.auto, '1');
      storageSet(STORAGE_KEYS.provider, name);
      storageSet(STORAGE_KEYS.pubkey, pubkey);

      return json({ connected: true, publicKey: pubkey, provider: name });
    } catch (e) {
      return json({ connected: false, error: e.message || 'Usuario canceló la conexión' });
    }
  };

  // ─── 2B. Reconexión automática silenciosa al recargar ───
  window.solanaAutoConnect = async function() {
    try {
      if (storageGet(STORAGE_KEYS.auto) !== '1') {
        return json({ connected: false });
      }
      const preferred = storageGet(STORAGE_KEYS.provider) || '';
      let resolved = resolveProvider(preferred);
      // Esperar brevemente si la extensión aún está inyectando window.solana
      for (let i = 0; i < 6 && !resolved; i++) {
        await new Promise(r => setTimeout(r, 120));
        resolved = resolveProvider(preferred);
      }
      if (!resolved) return json({ connected: false });

      const { provider, name } = resolved;
      let pubkey = provider.isConnected ? provider.publicKey?.toString() : null;
      if (!pubkey) {
        try {
          const resp = await provider.connect({ onlyIfTrusted: true });
          pubkey = (resp?.publicKey || provider.publicKey)?.toString();
        } catch (_) {
          // Algunos wallets (ej. Solflare) solo restauran si ya están conectados sin onlyIfTrusted
          pubkey = provider.isConnected ? provider.publicKey?.toString() : null;
        }
      }
      if (!pubkey) return json({ connected: false });

      _activeProvider = provider;
      _activeProviderName = name;
      bindProviderEvents(provider, name);
      storageSet(STORAGE_KEYS.pubkey, pubkey);
      storageSet(STORAGE_KEYS.provider, name);

      return json({
        connected: true,
        publicKey: pubkey,
        provider: name,
        savedName: storageGet(STORAGE_KEYS.name) || '',
      });
    } catch (e) {
      return json({ connected: false, error: e.message });
    }
  };

  // ─── 2C. Guardar nombre de perfil en sesión wallet ───
  window.solanaSaveProfileName = function(name) {
    if (name && typeof name === 'string' && name.trim()) {
      storageSet(STORAGE_KEYS.name, name.trim());
    }
    return json({ ok: true });
  };

  // ─── 3. Desconectar ───
  window.solanaDisconnect = async function() {
    try {
      clearSessionStorage();
      const resolved = resolveProvider();
      _activeProvider = null;
      _activeProviderName = null;
      if (resolved?.provider && typeof resolved.provider.disconnect === 'function') {
        await resolved.provider.disconnect();
      }
      return json({ disconnected: true });
    } catch (e) {
      return json({ disconnected: false, error: e.message });
    }
  };

  // ─── 4. Balance SOL ───
  window.solanaGetBalance = async function(pubkey) {
    try {
      const data = await rpc('getBalance', [pubkey]);
      const lamports = data.result?.value || 0;
      return json({ lamports: lamports, sol: lamports / 1e9 });
    } catch (e) {
      return json({ lamports: 0, sol: 0, error: e.message });
    }
  };

  // ─── 5. Balance SPL Token (USDC, etc.) ───
  window.solanaGetTokenBalance = async function(pubkey, mintAddress) {
    try {
      const data = await rpc('getTokenAccountsByOwner', [
        pubkey,
        { mint: mintAddress },
        { encoding: 'jsonParsed' },
      ]);
      const accs = data.result?.value || [];
      if (accs.length === 0) return json({ amount: 0, decimals: 6 });
      const info = accs[0].account.data.parsed.info;
      return json({
        amount: info.tokenAmount.uiAmount || 0,
        decimals: info.tokenAmount.decimals,
        rawAmount: info.tokenAmount.amount,
      });
    } catch (e) {
      return json({ amount: 0, decimals: 6, error: e.message });
    }
  };

  // ─── 6. Pubkey conectada actualmente ───
  window.solanaGetConnectedKey = function() {
    try {
      const resolved = resolveProvider();
      const sol = resolved?.provider;
      if (!sol || !sol.isConnected) return json({ connected: false, publicKey: null });
      return json({
        connected: true,
        publicKey: sol.publicKey?.toString() || null,
        provider: resolved.name,
      });
    } catch (e) {
      return json({ connected: false, publicKey: null });
    }
  };

  // ─── 7. Firmar mensaje ───
  window.solanaSignMessage = async function(message) {
    try {
      const resolved = resolveProvider();
      const sol = resolved?.provider;
      if (!sol) return json({ error: 'No wallet' });
      const encoded = new TextEncoder().encode(message);
      const { signature } = await sol.signMessage(encoded, 'utf8');
      return json({ signature: btoa(String.fromCharCode.apply(null, signature)) });
    } catch (e) {
      return json({ error: e.message });
    }
  };

  // ─── 8. Info del cluster ───
  window.solanaGetCluster = function() {
    return json({ rpc: DEVNET_RPC, cluster: 'devnet' });
  };

  // ─── 9. Verificar transacción ───
  window.solanaGetTransaction = async function(signature) {
    try {
      const data = await rpc('getTransaction', [signature, { encoding: 'jsonParsed', maxSupportedTransactionVersion: 0 }]);
      if (!data.result) return json({ found: false });
      return json({
        found: true,
        slot: data.result.slot,
        blockTime: data.result.blockTime,
        fee: data.result.meta?.fee || 0,
        err: data.result.meta?.err || null,
        explorer: 'https://explorer.solana.com/tx/' + signature + '?cluster=devnet',
      });
    } catch (e) {
      return json({ found: false, error: e.message });
    }
  };

  // ─── 10. Enviar SOL a una dirección (transacción real via Phantom/Solflare) ───
  window.solanaSendSOL = async function(toAddress, solAmount, groupName) {
    try {
      const resolved = resolveProvider();
      const sol = resolved?.provider;
      if (!sol || !sol.isConnected) return json({ success: false, error: 'Wallet no conectada' });

      // Esperar a que @solana/web3.js esté disponible
      let web3 = window.solanaWeb3;
      if (!web3) {
        if (!window.Buffer) {
          try {
            await new Promise((resolve, reject) => {
              const s = document.createElement('script');
              s.src = 'https://bundle.run/buffer@6.0.3';
              s.onload = () => {
                if (window.buffer && window.buffer.Buffer) {
                  window.Buffer = window.buffer.Buffer;
                  globalThis.Buffer = window.buffer.Buffer;
                }
                resolve();
              };
              s.onerror = reject;
              document.head.appendChild(s);
            });
          } catch (e) {
            console.warn('Buffer CDN fallback falló:', e);
          }
        }
        await new Promise((resolve, reject) => {
          const s = document.createElement('script');
          s.src = 'https://unpkg.com/@solana/web3.js@1.98.0/lib/index.iife.min.js';
          s.onload = resolve;
          s.onerror = reject;
          document.head.appendChild(s);
        });
        web3 = window.solanaWeb3;
      }
      if (!web3) return json({ success: false, error: '@solana/web3.js no disponible' });

      const fromPubkey = sol.publicKey;
      const toPubkey = new web3.PublicKey(toAddress);
      const lamports = Math.round(solAmount * web3.LAMPORTS_PER_SOL);

      // Intentar obtener blockhash con fallback RPC si el primario falla
      let connection = new web3.Connection(RPC_URLS[0], 'confirmed');
      let latest;
      for (let i = 0; i < RPC_URLS.length; i++) {
        try {
          connection = new web3.Connection(RPC_URLS[i], 'confirmed');
          latest = await connection.getLatestBlockhash('confirmed');
          break;
        } catch (err) {
          if (i === RPC_URLS.length - 1) throw err;
        }
      }

      const tx = new web3.Transaction().add(
        web3.SystemProgram.transfer({
          fromPubkey: fromPubkey,
          toPubkey: toPubkey,
          lamports: lamports,
        })
      );
      tx.recentBlockhash = latest.blockhash;
      tx.feePayer = fromPubkey;

      // Firmar y enviar via wallet (abre popup de confirmación)
      const sent = await sol.signAndSendTransaction(tx);
      const signature = sent?.signature || sent;

      // Esperar confirmación usando blockhash válido
      await connection.confirmTransaction({
        signature: signature,
        blockhash: latest.blockhash,
        lastValidBlockHeight: latest.lastValidBlockHeight,
      }, 'confirmed');

      // Notificar al backend en segundo plano para el log del vault (best-effort)
      postBackend('/api/vault/record-deposit', {
        fromAddress: fromPubkey.toString(),
        solAmount: solAmount,
        groupName: groupName || 'bote',
        signature: signature,
      }).catch(() => {});

      return json({
        success: true,
        signature: signature,
        explorer: 'https://explorer.solana.com/tx/' + signature + '?cluster=devnet',
        amount: solAmount,
        to: toAddress,
      });
    } catch (e) {
      return json({ success: false, error: e.message || 'Error al enviar transacción' });
    }
  };

  // ─── 11. Solicitar reembolso desde el vault (cancelación o gasto) ───
  window.solanaRequestRefund = async function(toAddress, solAmount, reason) {
    try {
      const lamports = Math.round(solAmount * 1e9);
      const res = await postBackend('/api/vault/refund', {
        toAddress,
        lamports,
        reason: reason || 'cancelación',
      });
      if (!res.ok) return json({ success: false, error: res.error });
      return json({
        success: true,
        signature: res.data.signature,
        explorer: res.data.explorer,
        refundedSOL: res.data.refundedSOL,
        vaultBalance: res.data.vaultBalance,
      });
    } catch (e) {
      return json({ success: false, error: e.message || 'No se pudo conectar al backend' });
    }
  };

  // ─── 11B. Solicitar reembolso en USDC desde el vault ───
  window.solanaRequestRefundUSDC = async function(toAddress, usdcAmount, reason) {
    try {
      const res = await postBackend('/api/vault/refund-usdc', {
        toAddress,
        usdcAmount: Number(usdcAmount),
        reason: reason || 'cancelación',
      });
      if (!res.ok) return json({ success: false, error: res.error });
      return json({
        success: true,
        signature: res.data.signature,
        explorer: res.data.explorer,
        refundedUSDC: res.data.refundedUSDC,
        vaultBalance: res.data.vaultBalance,
      });
    } catch (e) {
      return json({ success: false, error: e.message || 'No se pudo conectar al backend' });
    }
  };

  // ─── 12. Liquidar bote desde el vault (cierre y reparto) ───
  window.solanaSettleVault = async function(toAddress, solAmount, groupName) {
    try {
      const lamports = Math.round(solAmount * 1e9);
      const res = await postBackend('/api/vault/settle', {
        toAddress,
        lamports,
        groupName: groupName || 'bote',
      });
      if (!res.ok) return json({ success: false, error: res.error });
      return json({
        success: true,
        signature: res.data.signature,
        explorer: res.data.explorer,
        payoutSOL: res.data.amountSOL,
        vaultBalance: res.data.vaultBalance,
      });
    } catch (e) {
      return json({ success: false, error: e.message || 'No se pudo conectar al backend' });
    }
  };

  // ─── 12B. Liquidar bote en USDC desde el vault ───
  window.solanaSettleVaultUSDC = async function(toAddress, usdcAmount, groupName) {
    try {
      const res = await postBackend('/api/vault/settle-usdc', {
        toAddress,
        usdcAmount: Number(usdcAmount),
        groupName: groupName || 'bote',
      });
      if (!res.ok) return json({ success: false, error: res.error });
      return json({
        success: true,
        signature: res.data.signature,
        explorer: res.data.explorer,
        payoutUSDC: res.data.refundedUSDC,
        vaultBalance: res.data.vaultBalance,
      });
    } catch (e) {
      return json({ success: false, error: e.message || 'No se pudo conectar al backend' });
    }
  };

  // ─── 15. Enviar USDC a una dirección (transacción real via Phantom/Solflare) ───
  // Requiere que el vault ya haya creado el USDC mint y el usuario tenga tokens.
  window.solanaSendUSDC = async function(toAddress, usdcAmount, groupName) {
    try {
      console.log('[USDC] Iniciando envío:', { toAddress, usdcAmount, groupName });
      const resolved = resolveProvider();
      const sol = resolved?.provider;
      if (!sol || !sol.isConnected) return json({ success: false, error: 'Wallet no conectada' });

      let web3 = window.solanaWeb3;
      if (!web3) {
        // Cargar Buffer polyfill si no existe
        if (!window.Buffer) {
          try {
            await new Promise((resolve, reject) => {
              const s = document.createElement('script');
              s.src = 'https://bundle.run/buffer@6.0.3';
              s.onload = () => {
                if (window.buffer && window.buffer.Buffer) {
                  window.Buffer = window.buffer.Buffer;
                  globalThis.Buffer = window.buffer.Buffer;
                }
                resolve();
              };
              s.onerror = () => resolve(); // no fallar si Buffer no carga
              document.head.appendChild(s);
            });
          } catch (e) { console.warn('[USDC] Buffer polyfill no cargó:', e); }
        }
        await new Promise((resolve, reject) => {
          const s = document.createElement('script');
          s.src = 'https://unpkg.com/@solana/web3.js@1.98.0/lib/index.iife.min.js';
          s.onload = resolve;
          s.onerror = reject;
          document.head.appendChild(s);
        });
        web3 = window.solanaWeb3;
      }
      if (!web3) return json({ success: false, error: '@solana/web3.js no disponible' });

      // Obtener el mint USDC y la token account del vault desde el backend
      console.log('[USDC] Obteniendo info del vault desde:', backendBase());
      const infoResp = await fetch(backendBase() + '/api/vault/usdc-info');
      if (!infoResp.ok) return json({ success: false, error: 'No se pudo obtener info USDC del vault (HTTP ' + infoResp.status + ')' });
      const info = await infoResp.json();
      console.log('[USDC] Info vault:', info);
      if (!info.usdcMint) return json({ success: false, error: 'USDC mint no configurado en el vault. Ejecuta /api/setup/usdc primero.' });

      const mintPubkey = new web3.PublicKey(info.usdcMint);
      const fromPubkey = sol.publicKey;
      const toPubkey = new web3.PublicKey(toAddress);
      const amount = Math.round(usdcAmount * 1_000_000); // 6 decimales

      const TOKEN_PROGRAM_ID = new web3.PublicKey('TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA');
      const ASSOCIATED_TOKEN_PROGRAM_ID = new web3.PublicKey('ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL');
      const SYSVAR_RENT_PUBKEY = new web3.PublicKey('SysvarRent111111111111111111111111111111111');

      // Derivar ATAs
      function deriveATA(owner, mint) {
        return web3.PublicKey.findProgramAddressSync(
          [owner.toBuffer(), TOKEN_PROGRAM_ID.toBuffer(), mint.toBuffer()],
          ASSOCIATED_TOKEN_PROGRAM_ID
        )[0];
      }

      const fromATA = deriveATA(fromPubkey, mintPubkey);
      const toATA = deriveATA(toPubkey, mintPubkey);

      console.log('[USDC] fromPubkey:', fromPubkey.toString());
      console.log('[USDC] toPubkey:', toPubkey.toString());
      console.log('[USDC] fromATA:', fromATA.toString());
      console.log('[USDC] toATA:', toATA.toString());
      console.log('[USDC] mint:', mintPubkey.toString());
      console.log('[USDC] amount (raw):', amount);

      let connection = new web3.Connection(RPC_URLS[0], 'confirmed');
      let latest;
      for (let i = 0; i < RPC_URLS.length; i++) {
        try {
          connection = new web3.Connection(RPC_URLS[i], 'confirmed');
          latest = await connection.getLatestBlockhash('confirmed');
          break;
        } catch (err) {
          if (i === RPC_URLS.length - 1) throw err;
        }
      }

      const tx = new web3.Transaction();

      // Verificar si la ATA origen (fromATA) existe
      const fromATAInfo = await connection.getAccountInfo(fromATA);
      if (!fromATAInfo) {
        console.error('[USDC] ¡La ATA origen NO existe! El usuario no tiene tokens USDC de este mint.');
        return json({ success: false, error: 'No tienes tokens USDC de este mint. Pide tokens de prueba primero.' });
      }
      console.log('[USDC] ATA origen existe ✓');

      // Verificar si la ATA destino existe; si no, crear instrucción para crearla
      const toATAInfo = await connection.getAccountInfo(toATA);
      if (!toATAInfo) {
        console.log('[USDC] ATA destino no existe, creando instrucción...');
        // createAssociatedTokenAccountInstruction — necesita 7 keys
        const keys = [
          { pubkey: fromPubkey, isSigner: true, isWritable: true },            // payer
          { pubkey: toATA, isSigner: false, isWritable: true },                 // ata a crear
          { pubkey: toPubkey, isSigner: false, isWritable: false },             // owner de la ata
          { pubkey: mintPubkey, isSigner: false, isWritable: false },           // mint
          { pubkey: web3.SystemProgram.programId, isSigner: false, isWritable: false }, // system program
          { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },     // token program
          { pubkey: SYSVAR_RENT_PUBKEY, isSigner: false, isWritable: false },   // rent sysvar
        ];
        tx.add(new web3.TransactionInstruction({
          keys,
          programId: ASSOCIATED_TOKEN_PROGRAM_ID,
          data: new Uint8Array(0),
        }));
      } else {
        console.log('[USDC] ATA destino existe ✓');
      }

      // SPL Token transfer instruction (data = [3, ...u64 amount LE])
      // Usamos Uint8Array + DataView para evitar depender de Buffer
      const transferData = new Uint8Array(9);
      transferData[0] = 3; // Transfer instruction index
      const view = new DataView(transferData.buffer);
      // Escribir amount como u64 little-endian (2 × uint32)
      view.setUint32(1, amount & 0xffffffff, true);        // low 32 bits
      view.setUint32(5, Math.floor(amount / 0x100000000) & 0xffffffff, true); // high 32 bits

      tx.add(new web3.TransactionInstruction({
        keys: [
          { pubkey: fromATA, isSigner: false, isWritable: true },
          { pubkey: toATA, isSigner: false, isWritable: true },
          { pubkey: fromPubkey, isSigner: true, isWritable: false },
        ],
        programId: TOKEN_PROGRAM_ID,
        data: transferData,
      }));

      tx.recentBlockhash = latest.blockhash;
      tx.feePayer = fromPubkey;

      console.log('[USDC] Enviando transacción a Phantom para firmar...');
      const sent = await sol.signAndSendTransaction(tx);
      const signature = sent?.signature || sent;
      console.log('[USDC] TX firmada, esperando confirmación:', signature);

      await connection.confirmTransaction({
        signature: signature,
        blockhash: latest.blockhash,
        lastValidBlockHeight: latest.lastValidBlockHeight,
      }, 'confirmed');

      console.log('[USDC] ✅ TX confirmada:', signature);

      // Notificar al backend
      postBackend('/api/vault/record-deposit', {
        fromAddress: fromPubkey.toString(),
        usdcAmount: usdcAmount,
        groupName: groupName || 'bote',
        signature: signature,
        currency: 'USDC',
      }).catch(() => {});

      return json({
        success: true,
        signature: signature,
        explorer: 'https://explorer.solana.com/tx/' + signature + '?cluster=devnet',
        amount: usdcAmount,
        currency: 'USDC',
        to: toAddress,
      });
    } catch (e) {
      console.error('[USDC] sendUSDC error completo:', e);
      let msg;
      if (e && typeof e === 'object') {
        // Phantom a veces devuelve {code: 4001, message: "User rejected..."}
        if (e.code === 4001) {
          msg = 'Transacción rechazada por el usuario';
        } else if (e.message) {
          msg = e.message;
        } else {
          try { msg = JSON.stringify(e); } catch(_) { msg = e.toString(); }
        }
      } else {
        msg = String(e);
      }
      return json({ success: false, error: msg });
    }
  };

  // ─── 13. Info del vault (visualizar existencia) ───
  window.solanaGetVaultInfo = async function() {
    try {
      const resp = await fetch(backendBase() + '/api/vault/info');
      const data = await resp.json();
      return json(data);
    } catch (e) {
      return json({ exists: false, error: e.message });
    }
  };

  // ─── 14. Abrir URL externa de forma segura ───
  window.solanaOpenUrl = function(url) {
    try {
      window.open(url, '_blank', 'noopener,noreferrer');
    } catch (_) {}
  };

  console.log('🔗 SplitYield Solana Bridge cargado');
})();
