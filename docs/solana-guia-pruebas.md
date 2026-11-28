# SplitYield + Solana Devnet — Guía rápida para probar

## Requisitos previos
- **Node.js** (v18+)
- **Flutter SDK** (`>= 3.7.0`)
- **Google Chrome** con extensión **Phantom** (o **Solflare**) en modo **Solana Devnet** y algo de SOL de prueba (`https://faucet.solana.com`).

---

## 1. Encender la Bóveda local (Backend Solana Devnet)

En una terminal:

```bash
cd backend/solana-vault
npm install
node server.js
```

- Corre en `http://localhost:3456`.
- En el primer arranque crea automáticamente su wallet local en `.admin-wallet.json` (ignorado por Git, nunca se sube al repositorio).
- Los primeros depósitos desde Phantom fondean esa bóveda para poder probar reembolsos y liquidaciones en Devnet.

---

## 2. Encender el Frontend (Flutter Web)

En otra terminal:

```bash
cd frontend
flutter pub get
flutter run -d chrome
```

---

## 3. Flujo de prueba paso a paso

1. **Conectar wallet**: pulsa **"👻 Conectar Phantom"** y aprueba la conexión en la extensión.
2. **Probar reconexión automática**: termina el perfil y presiona `F5` en Chrome; volverá a entrar automáticamente sin pedir popup de nuevo y mostrando tu saldo real en SOL.
3. **Crear bote y ver Vault**: crea un bote con cuota pequeña (por ejemplo `$10 USDC` = `0.05 SOL`). Dentro del bote, toca **"Ver Vault en Explorer"** para comprobar la dirección y saldo on-chain.
4. **Aportar SOL real**: pulsa **"Aportar mi cuota"** → **"Enviar 0.0500 SOL con Phantom"** → confirma en Phantom.
5. **Cancelar con reembolso real**: en **"Aporte asegurado"**, pulsa **"Cancelar"** → el backend enviará de vuelta el reembolso menos la retención en SOL real.
6. **Liquidar al cierre**: en **"Check-in y cierre"** habilita asistencia, confirma llegada y pulsa **"Cerrar plan y repartir"** para liquidar on-chain.
7. **Cerrar sesión limpia**: en **Perfil**, toca **"Tu cuenta (Solana)"** para abrir tu wallet en Solana Explorer, o **"Cerrar sesión"** para desconectar la wallet y limpiar la sesión automática.
