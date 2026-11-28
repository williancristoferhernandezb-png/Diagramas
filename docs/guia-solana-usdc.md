# 🪙 Guía de Integración Solana — SOL + USDC (Dual Currency)

> **SplitYield** ahora soporta operaciones on-chain con **SOL nativo** y **USDC (stablecoin)**
> en Solana Devnet. Este documento explica cómo levantar todo en local y probar el flujo completo.

---

## 📋 Requisitos Previos

| Herramienta | Versión mínima | Para qué |
|---|---|---|
| **Node.js** | v18+ | Backend vault |
| **Flutter** | 3.7+ | Compilar frontend web |
| **Extensión Phantom** | Última | Wallet de prueba en el navegador |
| **Git** | 2.x | Clonar el repo |

> **Phantom** es la wallet recomendada. También soporta Solflare y Backpack.

---

## 🚀 Paso 1 — Clonar y preparar

```bash
git clone https://github.com/williancristoferhernandezb-png/Diagramas.git
cd Diagramas
```

---

## 🔧 Paso 2 — Levantar el Backend (Solana Vault)

```bash
cd backend/solana-vault
npm install
node server.js
```

Verás algo como:
```
🚀 SplitYield Backend REAL corriendo en http://localhost:3456
📡 Conectado a Solana Devnet
```

> El backend genera automáticamente una wallet vault en `.admin-wallet.json`.
> Este archivo **NO se sube al repo** (está en `.gitignore`).

---

## 🏗️ Paso 3 — Inicializar Solana Devnet

### 3A. Setup inicial (crear wallet + pedir SOL)

```bash
# En otra terminal:
curl -X POST http://localhost:3456/api/setup
```

Si el airdrop automático falla (es normal, Devnet tiene rate limits), el servidor responderá con la dirección de la wallet. Pide SOL manualmente:

1. Copia la `wallet` del response
2. Ve a https://faucet.solana.com
3. Pega la dirección, selecciona **Devnet**, pide **2 SOL**
4. Verifica:
```bash
curl http://localhost:3456/api/wallet/check
```

### 3B. Crear USDC de prueba

```bash
curl -X POST http://localhost:3456/api/setup/usdc
```

Esto crea un **token SPL** que simula USDC con 6 decimales y mintea **10,000 USDC** de prueba al vault.

> ⚠️ **IMPORTANTE:** Sin este paso, las operaciones en USDC no funcionarán.

---

## 🌐 Paso 4 — Compilar y servir el Frontend

```bash
cd frontend
flutter build web --release
```

Luego sirve los archivos estáticos. Opciones:

**Opción A — Servidor simple con Node:**
```bash
# Desde la raíz del proyecto:
npx serve frontend/build/web -l 8888
```

**Opción B — Python:**
```bash
cd frontend/build/web
python -m http.server 8888
```

**Opción C — Flutter dev server:**
```bash
cd frontend
flutter run -d chrome --web-port=8888
```

Abre **http://localhost:8888** en tu navegador.

---

## 🔗 Paso 5 — Configurar Phantom para Devnet

1. Abre la extensión **Phantom** en tu navegador
2. Ve a **⚙️ Settings → Developer Settings → Testnet Mode** → activar
3. Cambia la red a **Solana Devnet**
4. Pide SOL de prueba para tu wallet desde https://faucet.solana.com

---

## 📱 Flujo de Prueba Completo

### 🟢 Flujo con SOL (moneda nativa)

```
Usuario conecta Phantom
    ↓
Crea/entra a un grupo (currency = SOL)
    ↓
Deposita → Phantom pide confirmar TX → SOL se envía al vault
    ↓
Si cancela → Backend devuelve SOL al usuario (vault → wallet)
    ↓
Al cerrar grupo → Backend liquida y envía SOL a cada miembro
```

**Conversión de demo:** `$100 USD × 0.005 = 0.5 SOL`

### 🔵 Flujo con USDC (stablecoin)

```
Usuario conecta Phantom
    ↓
Crea/entra a un grupo (currency = USDC)
    ↓
Deposita → Phantom pide confirmar TX → USDC (SPL Token) se envía al vault
    ↓
Si cancela → Backend devuelve USDC al usuario (vault ATA → user ATA)
    ↓
Al cerrar grupo → Backend liquida y envía USDC a cada miembro
```

**Sin conversión:** `$100 USD = 100 USDC` (1:1)

> **ATA** = Associated Token Account. Es la cuenta de tokens SPL asociada a cada wallet.
> Se crea automáticamente si no existe.

---

## 🏗️ Arquitectura

```
┌──────────────────────────────────────────────────────────┐
│                    NAVEGADOR                              │
│                                                          │
│  ┌────────────┐    ┌──────────────────┐    ┌──────────┐ │
│  │ Flutter    │◄──►│ solana_bridge.js  │◄──►│ Phantom  │ │
│  │ (Dart)     │    │ (JS Bridge)      │    │ Wallet   │ │
│  │            │    │                  │    │          │ │
│  │ group.dart │    │ • solanaSendSOL  │    │ Firma TX │ │
│  │ store.dart │    │ • solanaSendUSDC │    │ on-chain │ │
│  └────────────┘    │ • solanaRefund*  │    └──────────┘ │
│                    │ • solanaSettle*  │                  │
│                    └────────┬─────────┘                  │
└─────────────────────────────┼────────────────────────────┘
                              │ HTTP (fetch)
                              ▼
              ┌───────────────────────────────┐
              │  Backend Node.js (:3456)      │
              │  backend/solana-vault/        │
              │                               │
              │  POST /api/vault/refund       │ ← Reembolso SOL
              │  POST /api/vault/refund-usdc  │ ← Reembolso USDC
              │  POST /api/vault/settle       │ ← Liquidación SOL
              │  POST /api/vault/settle-usdc  │ ← Liquidación USDC
              │  GET  /api/vault/info         │ ← Info + balances
              │  GET  /api/vault/usdc-info    │ ← Mint + ATA del USDC
              │  POST /api/setup              │ ← Inicializar wallet
              │  POST /api/setup/usdc         │ ← Crear token USDC
              └───────────────┬───────────────┘
                              │ @solana/web3.js
                              │ @solana/spl-token
                              ▼
                   ┌─────────────────────┐
                   │  Solana Devnet      │
                   │  (Blockchain real)  │
                   │                     │
                   │  • SOL transfers    │
                   │  • SPL Token (USDC) │
                   │  • ATAs automáticas │
                   └─────────────────────┘
```

---

## 📂 Archivos Modificados

| Archivo | Qué hace |
|---|---|
| `backend/solana-vault/server.js` | Endpoints USDC: `/api/vault/usdc-info`, `/api/vault/refund-usdc`, `/api/vault/settle-usdc`. Balance USDC en `/api/vault/info`. |
| `frontend/web/solana_bridge.js` | Funciones JS: `solanaSendUSDC()`, `solanaRequestRefundUSDC()`, `solanaSettleVaultUSDC()`. Manejo de ATAs y SPL Token transfer manual. |
| `frontend/lib/solana_web_browser.dart` | Bindings Dart↔JS: `sendUSDC()`, `requestRefundUSDC()`, `settleVaultUSDC()`. |
| `frontend/lib/solana_web_stub.dart` | Stubs no-op para compilación en plataformas no-web. |
| `frontend/lib/store.dart` | Campo `currency` en `Group`. Lógica dual en depósitos, reembolsos y balance USDC. |
| `frontend/lib/group.dart` | UI de depósito, cancelación y cierre ahora detecta la moneda y llama a la función correcta. |

---

## 🧪 Endpoints del Backend para testing manual

### Info y estado

```bash
# Estado general
curl http://localhost:3456/api/status

# Info del vault (balances SOL + USDC)
curl http://localhost:3456/api/vault/info

# Info USDC específica (mint, ATA, balance)
curl http://localhost:3456/api/vault/usdc-info
```

### Operaciones USDC

```bash
# Reembolso USDC (vault → usuario)
curl -X POST http://localhost:3456/api/vault/refund-usdc \
  -H "Content-Type: application/json" \
  -d '{"toAddress":"<WALLET_PUBKEY>","usdcAmount":50,"reason":"cancelación"}'

# Liquidación USDC (vault → usuario)
curl -X POST http://localhost:3456/api/vault/settle-usdc \
  -H "Content-Type: application/json" \
  -d '{"toAddress":"<WALLET_PUBKEY>","usdcAmount":100,"groupName":"Viaje Madrid"}'
```

### Operaciones SOL (ya existentes)

```bash
# Reembolso SOL
curl -X POST http://localhost:3456/api/vault/refund \
  -H "Content-Type: application/json" \
  -d '{"toAddress":"<WALLET_PUBKEY>","lamports":500000000,"reason":"cancelación"}'

# Liquidación SOL
curl -X POST http://localhost:3456/api/vault/settle \
  -H "Content-Type: application/json" \
  -d '{"toAddress":"<WALLET_PUBKEY>","lamports":500000000,"groupName":"Viaje Madrid"}'
```

---

## ❓ Troubleshooting

| Problema | Solución |
|---|---|
| `USDC mint no configurado` | Ejecuta `curl -X POST http://localhost:3456/api/setup/usdc` |
| `Fondos insuficientes en el vault` | La wallet vault necesita SOL. Pide en https://faucet.solana.com |
| `Wallet no conectada` | Revisa que Phantom esté en Devnet y conectada a la app |
| `@solana/web3.js no disponible` | El bridge lo carga automáticamente desde CDN. Verifica conexión a internet |
| `ATA no existe` | Se crea automáticamente al enviar USDC. El usuario necesita SOL para gas (~0.002 SOL) |
| Backend no arranca | Verifica `npm install` y que Node.js >= 18 |
| Flutter no compila | Verifica `flutter --version` >= 3.7.0, `flutter pub get` |

---

## 🔐 Seguridad

- `.admin-wallet.json` → **NUNCA** subir al repo (contiene la clave privada del vault)
- `node_modules/` → Ignorado en `.gitignore`
- El USDC de prueba **solo existe en Devnet**, no tiene valor real
- Las transacciones SOL en Devnet son con tokens de prueba (gratis via faucet)

---

## 📝 Notas para el equipo

1. **La moneda por defecto es USDC** en grupos nuevos
2. Los depósitos **SOL** usan `Phantom.signAndSendTransaction()` (el usuario firma)
3. Los depósitos **USDC** usan transferencias SPL Token (también firma el usuario)
4. Los reembolsos y liquidaciones los ejecuta el **backend** (el vault firma)
5. Cada vez que se reinicia el backend, se necesita hacer setup + setup/usdc de nuevo
6. Las wallet de prueba se persisten en `.admin-wallet.json` para no regenerar
