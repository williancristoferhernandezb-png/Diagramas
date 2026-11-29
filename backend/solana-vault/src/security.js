// Primitivas de seguridad sin dependencias externas: tokens de sesión (JWT HS256),
// cifrado de claves privadas (AES-256-GCM) y verificación de firmas ed25519 de Solana.

const crypto = require('crypto');
const { PublicKey, Keypair } = require('@solana/web3.js');

const b64url = (buf) => Buffer.from(buf).toString('base64url');

class Security {
  constructor({ jwtSecret, encryptionSecret }) {
    this.jwtKey = crypto.createHash('sha256').update(`jwt:${jwtSecret}`).digest();
    this.encKey = crypto.createHash('sha256').update(`enc:${encryptionSecret}`).digest();
  }

  signToken(payload, ttlSeconds = 60 * 60 * 24 * 30) {
    const header = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
    const now = Math.floor(Date.now() / 1000);
    const body = b64url(JSON.stringify({ ...payload, iat: now, exp: now + ttlSeconds }));
    const sig = b64url(crypto.createHmac('sha256', this.jwtKey).update(`${header}.${body}`).digest());
    return `${header}.${body}.${sig}`;
  }

  verifyToken(token) {
    if (typeof token !== 'string') return null;
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const expected = crypto.createHmac('sha256', this.jwtKey).update(`${parts[0]}.${parts[1]}`).digest();
    const given = Buffer.from(parts[2], 'base64url');
    if (given.length !== expected.length || !crypto.timingSafeEqual(given, expected)) return null;
    try {
      const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf-8'));
      if (!payload.exp || payload.exp < Math.floor(Date.now() / 1000)) return null;
      return payload;
    } catch (_) {
      return null;
    }
  }

  encrypt(bytes) {
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv('aes-256-gcm', this.encKey, iv);
    const enc = Buffer.concat([cipher.update(Buffer.from(bytes)), cipher.final()]);
    return `v1:${b64url(iv)}:${b64url(cipher.getAuthTag())}:${b64url(enc)}`;
  }

  decrypt(blob) {
    const [v, iv, tag, data] = String(blob).split(':');
    if (v !== 'v1') throw new Error('Formato de clave cifrada desconocido');
    const decipher = crypto.createDecipheriv('aes-256-gcm', this.encKey, Buffer.from(iv, 'base64url'));
    decipher.setAuthTag(Buffer.from(tag, 'base64url'));
    return Buffer.concat([decipher.update(Buffer.from(data, 'base64url')), decipher.final()]);
  }

  newKeypair() {
    const kp = Keypair.generate();
    return { keypair: kp, publicKey: kp.publicKey.toBase58(), secretEnc: this.encrypt(kp.secretKey) };
  }

  keypairFrom(secretEnc) {
    return Keypair.fromSecretKey(Uint8Array.from(this.decrypt(secretEnc)));
  }

  /** Hash con clave para códigos de un solo uso (no se guardan en claro). */
  hashCode(value) {
    return crypto.createHmac('sha256', this.jwtKey).update(String(value)).digest('hex');
  }
}

/** Verifica una firma ed25519 de `message` hecha por la wallet `address` (firma en base64). */
function verifySolanaSignature(address, message, signatureB64) {
  try {
    const pub = new PublicKey(address).toBytes();
    const sig = Buffer.from(signatureB64, 'base64');
    if (sig.length !== 64) return false;
    const key = crypto.createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: b64url(pub) }, format: 'jwk' });
    return crypto.verify(null, Buffer.from(message, 'utf-8'), key, sig);
  } catch (_) {
    return false;
  }
}

// Contraseñas: scrypt con sal propia por usuario. Formato: scrypt$N$r$p$sal$hash (base64url).
const SCRYPT = { N: 16384, r: 8, p: 1, keylen: 64 };
function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const hash = crypto.scryptSync(String(password), salt, SCRYPT.keylen, { N: SCRYPT.N, r: SCRYPT.r, p: SCRYPT.p });
  return ['scrypt', SCRYPT.N, SCRYPT.r, SCRYPT.p, salt.toString('base64url'), hash.toString('base64url')].join('$');
}
function verifyPassword(password, stored) {
  try {
    const [algo, N, r, p, salt, hash] = String(stored).split('$');
    if (algo !== 'scrypt') return false;
    const expected = Buffer.from(hash, 'base64url');
    const got = crypto.scryptSync(String(password), Buffer.from(salt, 'base64url'), expected.length, { N: +N, r: +r, p: +p });
    return crypto.timingSafeEqual(got, expected);
  } catch (_) {
    return false;
  }
}

const randomId = (prefix = '') => `${prefix}${crypto.randomBytes(9).toString('base64url')}`;

// Sin caracteres ambiguos (0/O, 1/I/L), igual que el cliente.
function groupCode() {
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  const bytes = crypto.randomBytes(6);
  return [...bytes].map((b) => alphabet[b % alphabet.length]).join('');
}

const otpCode = () => String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');

module.exports = { Security, verifySolanaSignature, hashPassword, verifyPassword, randomId, groupCode, otpCode };
