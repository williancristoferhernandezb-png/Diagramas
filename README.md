# Pernil

Botes compartidos en grupo sobre **Solana Devnet** con smart contract propio (`pernil-vault`), wallets custodiadas **Gas $0** (correo, contraseña o Google) y conexión directa con wallets externas (**Phantom**, **Solflare** y **Backpack** en escritorio y móvil).

---

## Arquitectura del repositorio

```
├── programs/pernil-vault/   # Smart contract en Rust (solana-program) desplegado en Devnet
├── backend/solana-vault/    # API REST en Node/Express 5 + cliente Solana + Postgres/JSON
├── frontend/                # App Flutter (Web, Android, iOS)
├── docs/                    # Guías de pruebas y especificación de API
└── render.yaml              # Blueprint de Render (API + Web estática + PostgreSQL)
```

---

## Smart Contract (`programs/pernil-vault`)

- **Network:** Solana Devnet
- **Program ID:** `6HWRgTinfTMoxXHEV7RmdvFdYG7QtfeqajGCdqTi6eRB`
- **Explorer:** `https://explorer.solana.com/address/6HWRgTinfTMoxXHEV7RmdvFdYG7QtfeqajGCdqTi6eRB?cluster=devnet`
- **PDAs determinísticas por bote:**
  - `Pot`: `["pot", code]`
  - `Vault`: `["vault", pot]`
  - `Member`: `["member", pot, wallet]`
- **Instrucciones:** `InitializePot`, `Deposit`, `CheckIn`, `CancelAndRefund` (retención y reembolso on-chain), `PayExpense`, `SettleMember` y `RecordExternalDeposit`.

### Compilar y probar el contrato

```bash
cd programs/pernil-vault
cargo test
cargo build-sbf
```

---

## Desarrollo local

### Requisitos
- **Node.js** >= 20
- **Flutter SDK** (`>= 3.7.0`, web habilitado)
- **Rust + Solana CLI / Agave** (opcional, solo si vas a recompilar o redesplegar `programs/pernil-vault`)

### 1. Backend (`backend/solana-vault`)

```bash
cd backend/solana-vault
npm install
AUTH_DEV_CODES=1 node server.js
```

- Escucha por defecto en `http://localhost:3456`.
- En el primer arranque crea `.admin-wallet.json` localmente (ignorado por Git).
- Para inicializar wallet/faucet en local: consulta [`docs/guia-solana-usdc.md`](docs/guia-solana-usdc.md).
- Variables principales en producción (ver [`render.yaml`](render.yaml)):
  - `PERNIL_PROGRAM_ID` (opcional; por defecto `6HWRgTinfTMoxXHEV7RmdvFdYG7QtfeqajGCdqTi6eRB`)
  - `SOLANA_RPC_URL` (opcional; por defecto Solana Devnet público)
  - `DATABASE_URL` (PostgreSQL; sin esta variable usa almacenamiento JSON en disco)
  - `ADMIN_WALLET_SECRET`, `USDC_MINT`, `JWT_SECRET`, `ADMIN_API_KEY`, `ALLOWED_ORIGINS`
  - Opcionales de auth: `GOOGLE_CLIENT_ID`, `RESEND_API_KEY`, `EMAIL_FROM`, `AUTH_DEV_CODES`

### 2. Frontend (`frontend`)

```bash
cd frontend
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3456
```

Para compilar la versión web estática (usada por Render y Vercel vía [`frontend/build-web.sh`](frontend/build-web.sh)):

```bash
cd frontend
flutter build web --release --dart-define=API_BASE_URL=https://pernil-api.onrender.com
```

---

## Pruebas

```bash
# Contrato Solana (Rust)
cd programs/pernil-vault && cargo test

# Backend (Node)
cd backend/solana-vault && npm test

# Frontend (Flutter)
cd frontend && flutter test
```

También existe una prueba end-to-end contra Devnet en [`backend/solana-vault/test/e2e-devnet.js`](backend/solana-vault/test/e2e-devnet.js) (`API_URL=http://127.0.0.1:3456 npm run test:devnet` con `AUTH_DEV_CODES=1`).

---

## Despliegue

- **Render:** Blueprint listo en [`render.yaml`](render.yaml) con `pernil-api` (Node), `pernil-web` (sitio estático Flutter con rewrites SPA para `/b/:code`) y `pernil-db` (PostgreSQL).
- **Vercel (alternativa para el frontend):** configurado en [`frontend/vercel.json`](frontend/vercel.json).

---

## Documentación adicional

- [`docs/guia-solana-usdc.md`](docs/guia-solana-usdc.md) — Puesta en marcha de Devnet (SOL + USDC)
- [`docs/solana-guia-pruebas.md`](docs/solana-guia-pruebas.md) — Flujo rápido de prueba en navegador con Phantom
- [`docs/api.md`](docs/api.md) — Especificación de endpoints de referencia
