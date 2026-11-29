// Pernil — Solana Wallet Bridge para Flutter Web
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

  function isMobileBrowser() {
    try {
      const ua = navigator.userAgent || '';
      return /iPhone|iPad|iPod|Android/i.test(ua) || (navigator.maxTouchPoints > 1 && /Macintosh/i.test(ua));
    } catch (_) {
      return false;
    }
  }

  function walletBrowseUrls() {
    try {
      const href = window.location.href;
      const origin = window.location.origin;
      const encUrl = encodeURIComponent(href);
      const encRef = encodeURIComponent(origin);
      return {
        currentUrl: href,
        phantomUrl: 'https://phantom.com/ul/browse/' + encUrl + '?ref=' + encRef,
        solflareUrl: 'https://solflare.com/ul/v1/browse/' + encUrl + '?ref=' + encRef,
      };
    } catch (_) {
      return { currentUrl: '', phantomUrl: '', solflareUrl: '' };
    }
  }

  // ─── 1. Detectar wallet (Phantom, Solflare, Backpack, etc.) ───
  window.solanaDetect = function() {
    const wallets = [];
    if (window.phantom?.solana || window.solana?.isPhantom) wallets.push('Phantom');
    if (window.solflare?.isSolflare || window.solana?.isSolflare) wallets.push('Solflare');
    if (window.backpack?.solana || window.solana?.isBackpack) wallets.push('Backpack');
    const resolved = resolveProvider();
    const urls = walletBrowseUrls();
    const mobile = isMobileBrowser();
    if (!resolved) {
      return json({
        found: false,
        name: null,
        wallets: [],
        isMobile: mobile,
        currentUrl: urls.currentUrl,
        phantomUrl: urls.phantomUrl,
        solflareUrl: urls.solflareUrl,
      });
    }
    return json({
      found: true,
      isPhantom: !!resolved.provider.isPhantom,
      isSolflare: !!resolved.provider.isSolflare,
      name: resolved.name,
      wallets: wallets.length ? wallets : [resolved.name],
      isMobile: mobile,
      currentUrl: urls.currentUrl,
      phantomUrl: urls.phantomUrl,
      solflareUrl: urls.solflareUrl,
    });
  };

  // ─── 2. Conectar wallet ───
  window.solanaConnect = async function(preferredName) {
    try {
      let resolved = resolveProvider(preferredName);
      for (let i = 0; i < 6 && !resolved; i++) {
        await new Promise(r => setTimeout(r, 120));
        resolved = resolveProvider(preferredName);
      }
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
      const res = await sol.signMessage(encoded, 'utf8');
      const sigBytes = res?.signature || res;
      if (!sigBytes || !sigBytes.length) return json({ error: 'La wallet no devolvió la firma' });
      let binary = '';
      for (let i = 0; i < sigBytes.length; i++) binary += String.fromCharCode(sigBytes[i]);
      return json({ signature: btoa(binary) });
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

  // ─── 10. Cargar @solana/web3.js bajo demanda (el IIFE trae su propio Buffer) ───
  let _web3Loading = null;
  function loadWeb3() {
    if (window.solanaWeb3) return Promise.resolve(window.solanaWeb3);
    if (!_web3Loading) {
      _web3Loading = new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = 'https://unpkg.com/@solana/web3.js@1.98.0/lib/index.iife.min.js';
        s.onload = () => (window.solanaWeb3 ? resolve(window.solanaWeb3) : reject(new Error('web3 no disponible')));
        s.onerror = () => { _web3Loading = null; reject(new Error('No se pudo cargar la librería de Solana. Revisa tu conexión.')); };
        document.head.appendChild(s);
      });
    }
    return _web3Loading;
  }

  function b64ToBytes(b64) {
    const bin = atob(b64);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }

  // ─── 11. Firmar y enviar una transacción armada por el servidor (base64) ───
  // El servidor construye el pago (monto, bóveda, reference) y la wallet solo lo firma.
  window.solanaSignAndSendSerialized = async function(txBase64) {
    try {
      const resolved = resolveProvider(_activeProviderName || '');
      const sol = resolved?.provider;
      if (!sol || !sol.isConnected) return json({ success: false, error: 'Conecta tu wallet para firmar el pago' });
      const web3 = await loadWeb3();
      const tx = web3.Transaction.from(b64ToBytes(txBase64));
      const sent = await sol.signAndSendTransaction(tx);
      const signature = sent?.signature || sent;
      if (!signature || typeof signature !== 'string') return json({ success: false, error: 'La wallet no devolvió la firma' });
      return json({ success: true, signature });
    } catch (e) {
      const msg = e?.message || String(e);
      const rejected = /reject|cancel|denied|declined/i.test(msg) || e?.code === 4001;
      return json({ success: false, rejected, error: rejected ? 'Cancelaste la firma en tu wallet' : msg });
    }
  };

  // ─── 12. Google Identity Services: access token para iniciar sesión ───
  let _gisLoading = null;
  function loadGis() {
    if (window.google?.accounts?.oauth2) return Promise.resolve();
    if (!_gisLoading) {
      _gisLoading = new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = 'https://accounts.google.com/gsi/client';
        s.async = true;
        s.onload = () => resolve();
        s.onerror = () => { _gisLoading = null; reject(new Error('No se pudo cargar Google. Revisa tu conexión.')); };
        document.head.appendChild(s);
      });
    }
    return _gisLoading;
  }

  // Precarga para que el popup se abra dentro del gesto del usuario.
  window.googlePreload = function() { loadGis().catch(() => {}); };

  window.googleAccessToken = function(clientId) {
    return new Promise((resolve) => {
      loadGis().then(() => {
        const client = window.google.accounts.oauth2.initTokenClient({
          client_id: clientId,
          scope: 'openid email profile',
          callback: (resp) => {
            if (resp && resp.access_token) resolve(json({ accessToken: resp.access_token }));
            else resolve(json({ error: resp?.error_description || resp?.error || 'Google no devolvió acceso' }));
          },
          error_callback: (err) => {
            const closed = err?.type === 'popup_closed' || err?.type === 'popup_failed_to_open';
            resolve(json({ error: closed ? 'Cerraste la ventana de Google' : (err?.message || 'No se pudo iniciar con Google'), cancelled: closed }));
          },
        });
        client.requestAccessToken({ prompt: '' });
      }).catch((e) => resolve(json({ error: e.message })));
    });
  };

  // ─── 14. Abrir URL externa o deep link de app móvil ───
  window.solanaOpenUrl = function(url) {
    try {
      window.open(url, '_blank', 'noopener,noreferrer');
    } catch (_) {}
  };

  // En Safari/móvil los Universal Links y esquemas solana: deben navegar en la pestaña actual.
  window.solanaOpenDeepLink = function(url) {
    try {
      window.location.assign(url);
    } catch (_) {}
  };

  console.log('🔗 Pernil Solana Bridge cargado');
})();
