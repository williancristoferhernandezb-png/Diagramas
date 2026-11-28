# SplitYield — Especificación Completa de Endpoints Backend (REST + Solana Actions)

Este documento define todos los endpoints que necesita el frontend de **SplitYield** (`lib/store.dart`, `lib/auth.dart`, `lib/home.dart`, `lib/group.dart`) junto con sus **Requests**, **Responses** y reglas de negocio exactas.

- **Base URL API:** `https://api.splityield.app/v1`
- **Base URL Solana Blinks:** `https://splityield.app/api/actions`
- **Autenticación:** `Authorization: Bearer <jwt>` (excepto endpoints públicos de auth y `GET /api/actions/...`)
- **Content-Type:** `application/json` (excepto OCR de recibos que usa `multipart/form-data`)
- **Moneda:** Todos los montos están expresados en **USDC** (6 decimales on-chain, retornados como `number` en JSON).

---

## 0. Convenciones, Enums y Formato de Errores

### Enums del dominio (sincronizados con `lib/store.dart`)
- `MStatus`: `"invited" | "paid" | "flaked" | "attended"`
- `EStatus`: `"pending" | "paid" | "rejected"`
- `ActivityType`: `"deposit" | "yield" | "vote" | "expense" | "penalty" | "settlement" | "info"`
- `Protocol`: `"Lulo" | "Kamino"` (`Lulo` = `0.065`, `Kamino` = `0.078`)
- `ExpenseCategory`: `"Alojamiento" | "Comida" | "Transporte" | "Actividad" | "Otro"`

### Formato estándar de error (`400`, `401`, `403`, `404`, `409`, `422`)
```json
{
  "error": {
    "code": "INSUFFICIENT_VAULT",
    "message": "El monto supera el saldo disponible en el bote ($280.00)",
    "details": {
      "vaultBalance": 280.0,
      "requested": 350.0
    }
  }
}
```

---

## 1. Autenticación, Perfil y Wallet Embebida (Privy / Dynamic)

### `POST /auth/otp/send`
Envía un código de 6 dígitos al correo para iniciar sesión sin contraseñas.

**Request**
```json
{
  "email": "alex@correo.com"
}
```

**Response `200 OK`**
```json
{
  "sent": true,
  "email": "alex@correo.com",
  "expiresInSeconds": 300,
  "resendAfterSeconds": 30
}
```

---

### `POST /auth/otp/verify`
Valida el OTP de 6 dígitos, aprovisiona la wallet embebida en Solana (si es usuario nuevo) y devuelve el JWT.

**Request**
```json
{
  "email": "alex@correo.com",
  "code": "482910"
}
```

**Response `200 OK`**
```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiIs...",
  "refreshToken": "rt_9f8a7b6c...",
  "isNewUser": true,
  "user": {
    "id": "usr_01",
    "name": "Alex",
    "emoji": "🦊",
    "email": "alex@correo.com",
    "authMethod": "Correo",
    "wallet": "7xKp9mQ2vR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mA",
    "balance": 0.0,
    "faceIdPay": true,
    "notifDeposits": true,
    "notifVotes": true
  }
}
```

---

### `POST /auth/social`
Login mediante **Passkey / Biometría**, **Google** o **Apple** usando el token de identidad emitido por Privy o Dynamic.

**Request**
```json
{
  "provider": "Passkey",
  "identityToken": "privy_id_token_xyz...",
  "passkeyCredentialId": "cred_abc123"
}
```
> `provider` acepta `"Passkey" | "Google" | "Apple"`.

**Response `200 OK`**
```json
{
  "accessToken": "eyJhbGciOiJIUzI1NiIs...",
  "refreshToken": "rt_9f8a7b6c...",
  "isNewUser": false,
  "user": {
    "id": "usr_01",
    "name": "Alex",
    "emoji": "🦊",
    "email": "alex@splityield.app",
    "authMethod": "Face ID / Huella",
    "wallet": "7xKp9mQ2vR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mA",
    "balance": 150.0,
    "faceIdPay": true,
    "notifDeposits": true,
    "notifVotes": true
  }
}
```

---

### `POST /auth/logout`
Revoca el `refreshToken` de la sesión actual.

**Request**
```json
{
  "refreshToken": "rt_9f8a7b6c..."
}
```

**Response `204 No Content`** (sin cuerpo)

---

### `GET /me`
Obtiene el perfil del usuario, métricas de portafolio, rendimiento total y tasa de asistencia (`reliabilityScore`).

**Response `200 OK`**
```json
{
  "id": "usr_01",
  "name": "Alex",
  "emoji": "🦊",
  "email": "alex@splityield.app",
  "authMethod": "Face ID / Huella",
  "wallet": "7xKp9mQ2vR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mA",
  "gasSponsored": true,
  "balance": 150.0,
  "lockedInGroups": 100.0,
  "totalYield": 1.84,
  "totalPortfolio": 251.84,
  "activeGroupsCount": 1,
  "totalActionItems": 2,
  "reliabilityScore": 100,
  "preferences": {
    "faceIdPay": true,
    "notifDeposits": true,
    "notifVotes": true
  }
}
```

---

### `PATCH /me`
Actualiza nombre, emoji o preferencias del perfil.

**Request**
```json
{
  "name": "Alex M.",
  "emoji": "🦁",
  "preferences": {
    "faceIdPay": true,
    "notifDeposits": true,
    "notifVotes": false
  }
}
```

**Response `200 OK`**
```json
{
  "id": "usr_01",
  "name": "Alex M.",
  "emoji": "🦁",
  "preferences": {
    "faceIdPay": true,
    "notifDeposits": true,
    "notifVotes": false
  }
}
```

---

### `POST /me/wallet/export`
Inicia el flujo de respaldo/exportación segura de clave privada (delegado al enclave de Privy/Dynamic).

**Request**
```json
{
  "biometricAssertion": "signed_webauthn_challenge"
}
```

**Response `200 OK`**
```json
{
  "exportSessionUrl": "https://auth.privy.io/export?session=exp_123",
  "expiresInSeconds": 60
}
```

---

## 2. Wallet y Recargas USDC

### `POST /wallet/topup`
Recarga USDC al saldo disponible del usuario (on-ramp con tarjeta o transferencia instantánea).

**Request**
```json
{
  "amount": 100.0,
  "method": "card",
  "cardLast4": "4242"
}
```

**Response `200 OK`**
```json
{
  "transactionId": "tx_topup_01",
  "amount": 100.0,
  "fee": 0.0,
  "gasFee": 0.0,
  "newBalance": 250.0,
  "txSignature": "5xK9vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mP4q"
}
```

---

### `GET /wallet/receive`
Devuelve la dirección Solana del usuario y el URI estándar de **Solana Pay** para generar el QR.

**Response `200 OK`**
```json
{
  "wallet": "7xKp9mQ2vR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mA",
  "solanaPayUri": "solana:7xKp9mQ2vR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mA?spl-token=EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v",
  "network": "solana-mainnet",
  "token": "USDC"
}
```

---

## 3. Botes (Grupos), Invitaciones y Códigos

### `GET /groups`
Lista todos los botes en los que participa el usuario con sus métricas financieras calculadas y conteo de acciones pendientes.

**Response `200 OK`**
```json
{
  "groups": [
    {
      "id": "grp_01",
      "code": "TULUM7",
      "name": "Viaje a Tulum",
      "emoji": "🌴",
      "quota": 100.0,
      "penalty": 0.5,
      "apy": 0.065,
      "protocol": "Lulo",
      "date": "2026-12-21T18:00:00Z",
      "checkInOpen": false,
      "committed": 4,
      "deposits": 400.0,
      "penalties": 0.0,
      "yieldEarned": 1.84,
      "spent": 0.0,
      "vault": 401.84,
      "needed": 3,
      "pendingVotes": 1,
      "pendingApprovals": 1,
      "settled": null,
      "members": [
        { "id": "usr_01", "name": "Alex", "emoji": "🦊", "status": "paid" },
        { "id": "usr_02", "name": "Ana", "emoji": "🦊", "status": "paid" },
        { "id": "usr_03", "name": "Luis", "emoji": "🐻", "status": "paid" },
        { "id": "usr_04", "name": "Sofi", "emoji": "🌸", "status": "invited" },
        { "id": "usr_05", "name": "Marco", "emoji": "🐙", "status": "paid" }
      ]
    }
  ]
}
```

---

### `POST /groups`
Crea un nuevo bote en Supabase, despliega/asigna el escrow en Solana y crea la primera votación automática de fecha en Pollar.

**Request**
```json
{
  "name": "Finde en la playa",
  "emoji": "✈️",
  "quota": 80.0,
  "penalty": 0.5,
  "protocol": "Lulo",
  "date": "2026-12-27T15:00:00Z",
  "invitees": [
    { "name": "Ana", "emoji": "🦊", "contact": "ana@correo.com" },
    { "name": "Luis", "emoji": "🐻", "contact": "luis@correo.com" },
    { "name": "Sofi", "emoji": "🌸", "contact": "sofi@correo.com" }
  ]
}
```

**Response `201 Created`**
```json
{
  "id": "grp_02",
  "code": "PLAYA8",
  "name": "Finde en la playa",
  "emoji": "✈️",
  "quota": 80.0,
  "penalty": 0.5,
  "apy": 0.065,
  "protocol": "Lulo",
  "date": "2026-12-27T15:00:00Z",
  "escrowAddress": "Escrow9vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9m",
  "inviteUrl": "https://splityield.app/b/PLAYA8",
  "blinkUrl": "solana-action:https://splityield.app/api/actions/groups/PLAYA8",
  "checkInOpen": false,
  "vault": 0.0,
  "yieldEarned": 0.0,
  "members": [
    { "id": "usr_01", "name": "Alex", "emoji": "🦊", "status": "invited" },
    { "id": "usr_02", "name": "Ana", "emoji": "🦊", "status": "invited" },
    { "id": "usr_03", "name": "Luis", "emoji": "🐻", "status": "invited" },
    { "id": "usr_04", "name": "Sofi", "emoji": "🌸", "status": "invited" }
  ],
  "polls": [
    {
      "id": "poll_01",
      "question": "¿Qué fecha les cuadra mejor?",
      "authorId": "usr_01",
      "closed": false,
      "options": [
        { "text": "Viernes", "voters": [] },
        { "text": "Sábado", "voters": [] },
        { "text": "Domingo", "voters": [] }
      ]
    }
  ]
}
```

---

### `GET /groups/:groupId`
Devuelve el detalle completo del bote (miembros, encuestas, gastos, rendimiento y liquidación si está cerrado).

**Response `200 OK`**
```json
{
  "id": "grp_01",
  "code": "TULUM7",
  "name": "Viaje a Tulum",
  "emoji": "🌴",
  "quota": 100.0,
  "penalty": 0.5,
  "apy": 0.065,
  "protocol": "Lulo",
  "date": "2026-12-21T18:00:00Z",
  "checkInOpen": false,
  "deposits": 400.0,
  "penalties": 0.0,
  "yieldEarned": 1.84,
  "dailyYieldRate": 0.0715,
  "projectedYieldToEvent": 1.71,
  "spent": 0.0,
  "vault": 401.84,
  "needed": 3,
  "members": [ ... ],
  "polls": [ ... ],
  "expenses": [ ... ],
  "settled": null
}
```

---

### `GET /groups/preview?code=SOFI26`
Previsualiza la información básica de un bote antes de confirmar el ingreso (`previewByCode`).

**Response `200 OK`**
```json
{
  "id": "grp_09",
  "code": "SOFI26",
  "name": "Cumple de Sofi",
  "emoji": "🎂",
  "quota": 40.0,
  "penalty": 0.5,
  "apy": 0.065,
  "protocol": "Lulo",
  "date": "2026-12-06T20:00:00Z",
  "committedCount": 2,
  "totalMembers": 3,
  "alreadyMember": false
}
```
> Si el código no tiene 6 caracteres alfanuméricos o no existe: `404 Not Found` (`INVALID_GROUP_CODE`).

---

### `POST /groups/join`
Agrega al usuario autenticado como miembro (`status: "invited"`) del bote correspondiente al código o enlace Blink.

**Request**
```json
{
  "code": "SOFI26"
}
```

**Response `200 OK`**
```json
{
  "joined": true,
  "alreadyMember": false,
  "group": {
    "id": "grp_09",
    "code": "SOFI26",
    "name": "Cumple de Sofi",
    "emoji": "🎂",
    "quota": 40.0,
    "penalty": 0.5,
    "apy": 0.065,
    "protocol": "Lulo"
  }
}
```

---

### `POST /groups/:groupId/invite`
Agrega nuevos invitados a un bote activo.

**Request**
```json
{
  "invitees": [
    { "name": "Vale", "emoji": "🦄", "contact": "vale@correo.com" },
    { "name": "Diego", "emoji": "🐯", "contact": "diego@correo.com" }
  ]
}
```

**Response `200 OK`**
```json
{
  "addedCount": 2,
  "members": [
    { "id": "usr_06", "name": "Vale", "emoji": "🦄", "status": "invited" },
    { "id": "usr_07", "name": "Diego", "emoji": "🐯", "status": "invited" }
  ]
}
```

---

## 4. Depósitos, DeFi (Lulo / Kamino) y Escudo Anti-Cancelación

### `POST /groups/:groupId/deposit`
Ejecuta el aporte de la cuota en USDC con gas patrocinado (`$0.00`), cambia el estado del miembro a `"paid"` e invierte los fondos automáticamente en la estrategia activa (`Lulo` o `Kamino`).

**Request**
```json
{
  "method": "wallet_balance",
  "biometricAssertion": "signed_webauthn_challenge"
}
```
> `method` acepta `"wallet_balance" | "solana_pay_qr" | "card"`.

**Response `200 OK`**
```json
{
  "status": "paid",
  "amount": 100.0,
  "gasFee": 0.0,
  "protocol": "Lulo",
  "apy": 0.065,
  "txSignature": "3mQ8vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9kL7z",
  "userBalance": 150.0,
  "vault": 401.84
}
```

---

### `PATCH /groups/:groupId/protocol`
Cambia la estrategia DeFi del bote entre **Lulo** y **Kamino** (solo antes del cierre).

**Request**
```json
{
  "protocol": "Kamino"
}
```

**Response `200 OK`**
```json
{
  "groupId": "grp_01",
  "protocol": "Kamino",
  "apy": 0.078,
  "txSignature": "4zR2vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mX1n"
}
```

---

### `GET /groups/:groupId/yield`
Devuelve telemetría actualizada del rendimiento generado en Lulo/Kamino para alimentar el ticker en vivo.

**Response `200 OK`**
```json
{
  "groupId": "grp_01",
  "protocol": "Lulo",
  "apy": 0.065,
  "vault": 401.8412,
  "yieldEarned": 1.8412,
  "dailyYieldRate": 0.0715,
  "projectedYieldToEvent": 1.716
}
```

---

### `POST /groups/:groupId/cancel`
Cancela la asistencia del usuario (o simula cancelación en entorno demo), aplica la retención anti-cancelación (`quota * penalty`) a favor de los asistentes y reembolsa `quota * (1 - penalty)` en USDC.

**Request**
```json
{
  "memberId": "usr_01"
}
```

**Response `200 OK`**
```json
{
  "memberId": "usr_01",
  "status": "flaked",
  "retainedPenalty": 50.0,
  "refundedAmount": 50.0,
  "gasFee": 0.0,
  "txSignature": "9pL1vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9bV3c",
  "vault": 351.84,
  "penaltiesTotal": 50.0
}
```
> Error `409 Conflict` (`VAULT_INSOLVENT_FOR_CANCEL`) si los gastos ya reembolsados consumieron parte del depósito y `vault < refund`.

---

## 5. Solana Actions (Blinks) y Solana Pay

### `GET /api/actions/groups/:code`
Endpoint público estándar de **Solana Actions (Blink)** para que WhatsApp/X/Discord muestren la tarjeta de invitación y depósito en 1 clic.

**Response `200 OK`**
```json
{
  "icon": "https://splityield.app/icons/Icon-512.png",
  "title": "Únete a 🌴 Viaje a Tulum",
  "description": "Aporte: $100 USDC · Rinde 6.5% anual en Lulo · Retención anti-cancelación: 50%.",
  "label": "Aportar $100 USDC",
  "links": {
    "actions": [
      {
        "label": "Aportar $100 USDC (Gas $0)",
        "href": "/api/actions/groups/TULUM7"
      }
    ]
  }
}
```

---

### `POST /api/actions/groups/:code`
Construye la transacción serializada de Solana (transferencia USDC al escrow + depósito en Lulo/Kamino con Fee Payer patrocinado).

**Request**
```json
{
  "account": "7xKp9mQ2vR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9mA"
}
```

**Response `200 OK`**
```json
{
  "transaction": "AQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAA...",
  "message": "Aporte de $100 USDC a 🌴 Viaje a Tulum listo (Gas $0)"
}
```

---

## 6. Votaciones Rápidas (Pollar)

### `GET /groups/:groupId/polls`
Lista las encuestas abiertas y cerradas del bote con detección de empates.

**Response `200 OK`**
```json
{
  "polls": [
    {
      "id": "poll_01",
      "question": "¿Qué hotel reservamos?",
      "authorId": "usr_02",
      "closed": false,
      "totalVotes": 3,
      "isTie": false,
      "winners": ["Airbnb cerca del cenote 🏡"],
      "createdAt": "2026-11-27T18:00:00Z",
      "options": [
        { "index": 0, "text": "Selina 🏝️", "voters": ["usr_05"] },
        { "index": 1, "text": "Airbnb cerca del cenote 🏡", "voters": ["usr_02", "usr_03"] },
        { "index": 2, "text": "Hostal centro 🎒", "voters": [] }
      ]
    }
  ]
}
```

---

### `POST /groups/:groupId/polls`
Crea una nueva votación dentro del bote.

**Request**
```json
{
  "question": "¿Dónde cenamos?",
  "options": ["Tacos 🌮", "Sushi 🍣", "Pizza 🍕"]
}
```

**Response `201 Created`**
```json
{
  "id": "poll_03",
  "question": "¿Dónde cenamos?",
  "authorId": "usr_01",
  "closed": false,
  "totalVotes": 0,
  "isTie": false,
  "winners": [],
  "options": [
    { "index": 0, "text": "Tacos 🌮", "voters": [] },
    { "index": 1, "text": "Sushi 🍣", "voters": [] },
    { "index": 2, "text": "Pizza 🍕", "voters": [] }
  ]
}
```

---

### `POST /groups/:groupId/polls/:pollId/vote`
Registra o retira (toggle) el voto del usuario autenticado en una opción.

**Request**
```json
{
  "optionIndex": 1
}
```

**Response `200 OK`**
```json
{
  "pollId": "poll_01",
  "myVoteIndex": 1,
  "totalVotes": 4,
  "options": [
    { "index": 0, "text": "Selina 🏝️", "voters": ["usr_05"] },
    { "index": 1, "text": "Airbnb cerca del cenote 🏡", "voters": ["usr_01", "usr_02", "usr_03"] },
    { "index": 2, "text": "Hostal centro 🎒", "voters": [] }
  ]
}
```

---

### `POST /groups/:groupId/polls/:pollId/close`
Cierra la votación y fija el ganador o empate.

**Response `200 OK`**
```json
{
  "pollId": "poll_01",
  "closed": true,
  "totalVotes": 4,
  "isTie": false,
  "winners": ["Airbnb cerca del cenote 🏡"]
}
```

---

## 7. Gastos, OCR de Recibos y Reembolsos Instantáneos

### `POST /expenses/ocr`
Procesa una foto o PDF de ticket (`multipart/form-data` con campo `file` y `category` opcional) para autocompletar el gasto.

**Request (`multipart/form-data`)**
- `file`: imagen `.jpg` / `.png` o `.pdf`
- `category` (opcional): `"Comida"`

**Response `200 OK`**
```json
{
  "receiptUrl": "https://cdn.splityield.app/receipts/rec_8821.jpg",
  "extracted": {
    "desc": "Cena en la playa",
    "amount": 64.50,
    "category": "Comida",
    "currency": "USDC",
    "confidence": 0.94
  }
}
```

---

### `GET /groups/:groupId/expenses`
Lista los gastos del bote ordenados por prioridad (pendientes de tu voto primero).

**Response `200 OK`**
```json
{
  "spent": 0.0,
  "needed": 3,
  "expenses": [
    {
      "id": "exp_01",
      "payerId": "usr_02",
      "desc": "Seña del hotel",
      "amount": 120.0,
      "category": "Alojamiento",
      "hasReceipt": true,
      "receiptUrl": "https://cdn.splityield.app/receipts/rec_101.jpg",
      "status": "pending",
      "yes": ["usr_02", "usr_03"],
      "no": [],
      "txSignature": null,
      "createdAt": "2026-11-27T19:10:00Z"
    }
  ]
}
```

---

### `POST /groups/:groupId/expenses`
Crea una solicitud de reembolso desde el bote. Valida que el usuario haya aportado, que `amount > 0` y que `amount <= vault`. El creador cuenta automáticamente con 1 voto a favor (`yes`).

**Request**
```json
{
  "desc": "Cena en la playa",
  "amount": 64.5,
  "category": "Comida",
  "hasReceipt": true,
  "receiptUrl": "https://cdn.splityield.app/receipts/rec_8821.jpg"
}
```

**Response `201 Created`**
```json
{
  "id": "exp_02",
  "payerId": "usr_01",
  "desc": "Cena en la playa",
  "amount": 64.5,
  "category": "Comida",
  "hasReceipt": true,
  "receiptUrl": "https://cdn.splityield.app/receipts/rec_8821.jpg",
  "status": "pending",
  "yes": ["usr_01"],
  "no": [],
  "needed": 3,
  "createdAt": "2026-11-27T21:15:00Z"
}
```

---

### `POST /groups/:groupId/expenses/:expenseId/vote`
Aprueba o rechaza un gasto pendiente. Al alcanzar `needed` votos a favor, el backend retira el monto de Lulo/Kamino y transfiere el reembolso en USDC al pagador al instante (`Gas $0`).

**Request**
```json
{
  "approve": true
}
```

**Response `200 OK`**
```json
{
  "expenseId": "exp_01",
  "status": "paid",
  "yes": ["usr_02", "usr_03", "usr_01"],
  "no": [],
  "reimbursedAmount": 120.0,
  "gasFee": 0.0,
  "txSignature": "8wN4vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9rT6y",
  "newVault": 281.84
}
```

---

## 8. Check-in Anti-Cancelación y Cierre / Liquidación

### `POST /groups/:groupId/checkin/open`
Habilita la ventana de confirmación de asistencia para el día del plan.

**Response `200 OK`**
```json
{
  "groupId": "grp_01",
  "checkInOpen": true,
  "openedAt": "2026-11-27T21:20:00Z"
}
```

---

### `POST /groups/:groupId/checkin`
Confirma la asistencia de un participante (`paid -> attended`).

**Request**
```json
{
  "memberId": "usr_01",
  "biometricAssertion": "signed_webauthn_challenge"
}
```

**Response `200 OK`**
```json
{
  "memberId": "usr_01",
  "status": "attended",
  "attendedCount": 2,
  "pendingCheckIns": 2
}
```

---

### `GET /groups/:groupId/settlement/preview?projectPendingAsFlaked=true`
Calcula en vivo la vista previa del reparto por asistente y el desglose individual (`MemberSettlement`).

**Response `200 OK`**
```json
{
  "deposits": 200.0,
  "penalties": 100.0,
  "yieldEarned": 10.0,
  "spent": 0.0,
  "pool": 310.0,
  "perAttendee": 155.0,
  "flakerRefund": 50.0,
  "attendees": 2,
  "flakers": 2,
  "pendingCheckIns": 0,
  "subsidyPerAttendee": 50.0,
  "yieldPerAttendee": 5.0,
  "expenseSharePerAttendee": 0.0,
  "netPerAttendee": 55.0,
  "normalNetWithoutFlakers": 2.5,
  "ledger": [
    {
      "memberId": "usr_01",
      "name": "Alex",
      "status": "attended",
      "deposited": 100.0,
      "reimbursedMidTrip": 0.0,
      "penaltyPaid": 0.0,
      "subsidyReceived": 50.0,
      "yieldReceived": 5.0,
      "finalPayout": 155.0,
      "netDelta": 55.0
    },
    {
      "memberId": "usr_05",
      "name": "Marco",
      "status": "flaked",
      "deposited": 100.0,
      "reimbursedMidTrip": 0.0,
      "penaltyPaid": 50.0,
      "subsidyReceived": 0.0,
      "yieldReceived": 0.0,
      "finalPayout": 50.0,
      "netDelta": -50.0
    }
  ]
}
```

---

### `POST /groups/:groupId/settle`
Cierra el bote de forma idempotente: requiere `checkInOpen == true` y al menos 1 asistente (`attended >= 1`). Convierte a los `paid` sin check-in en `flaked`, retira el total de Lulo/Kamino y distribuye los USDC en una transacción patrocinada.

**Request**
```json
{
  "confirmPendingAsFlaked": true
}
```

**Response `200 OK`**
```json
{
  "settled": true,
  "txSignature": "2kM7vP2mR8nL4wZ1sB6cT3yD5fH8jN2pW4qE9zQ8w",
  "protocolWithdrawn": "Lulo",
  "gasFee": 0.0,
  "settlement": {
    "deposits": 200.0,
    "penalties": 100.0,
    "yieldEarned": 10.0,
    "spent": 0.0,
    "pool": 310.0,
    "perAttendee": 155.0,
    "flakerRefund": 50.0,
    "attendees": 2,
    "flakers": 2,
    "subsidyPerAttendee": 50.0,
    "yieldPerAttendee": 5.0,
    "expenseSharePerAttendee": 0.0,
    "netPerAttendee": 55.0,
    "ledger": [ ... ]
  }
}
```
> Error `422 Unprocessable Entity` (`NO_ATTENDEES_CHECKED_IN`) si `attended == 0` o `checkInOpen == false`.

---

## 9. Actividad y Eventos Realtime (Supabase)

### `GET /activity?filter=all&limit=50`
Devuelve el historial filtrado de movimientos del usuario.
- `filter`: `"all" | "money" | "decisions" | "penalties"`

**Response `200 OK`**
```json
{
  "items": [
    {
      "id": "act_01",
      "groupId": "grp_01",
      "group": "🌴 Viaje a Tulum",
      "type": "expense",
      "text": "Ana solicitó reembolso por la seña del hotel ($120.00)",
      "createdAt": "2026-11-27T19:10:00Z"
    }
  ]
}
```

### Canal Realtime (`supabase.channel('group:${groupId}')`)
Eventos emitidos en vivo al frontend para sincronizar el estado sin recargar:
- `member.deposited` (`{ memberId, vault, yieldEarned }`)
- `member.cancelled` (`{ memberId, retainedPenalty, vault }`)
- `member.checked_in` (`{ memberId, attendedCount }`)
- `poll.updated` (`{ pollId, options, closed, winners }`)
- `expense.updated` (`{ expenseId, status, yes, no, txSignature }`)
- `group.settled` (`{ settlement, txSignature }`)
