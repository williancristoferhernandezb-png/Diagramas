// Operaciones on-chain de Pernil sobre Solana.
// - Cada bote tiene su bóveda (keypair propia); el admin paga las comisiones.
// - Los depósitos llevan una "reference" (convención Solana Pay) para encontrarlos y verificarlos.
// - USDC es un token SPL de prueba cuyo mint controla el admin (faucet y rendimiento simulado).

const {
  PublicKey, Transaction, SystemProgram, LAMPORTS_PER_SOL, sendAndConfirmTransaction,
} = require('@solana/web3.js');
const {
  getAssociatedTokenAddressSync, createAssociatedTokenAccountIdempotentInstruction,
  createTransferCheckedInstruction, createMintToCheckedInstruction, getAccount,
} = require('@solana/spl-token');
const P = require('./program');

const USDC_DECIMALS = 6;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

class Chain {
  constructor({ connection, getAdmin, getUsdcMint, solPerUsd, log }) {
    this.connection = connection;
    this.getAdmin = getAdmin;
    this.getUsdcMint = getUsdcMint;
    this.solPerUsd = solPerUsd;
    this.log = log;
  }

  get admin() {
    const a = this.getAdmin();
    if (!a) throw new Error('La wallet del servidor no está configurada');
    return a;
  }

  get mint() {
    const m = this.getUsdcMint();
    if (!m) throw new Error('El USDC de prueba no está configurado en el servidor');
    return m;
  }

  /** Monto en unidades base: micro-USDC o lamports (SOL con tasa fija de demo). */
  baseUnits(amountUsd, currency) {
    if (currency === 'SOL') return BigInt(Math.round(amountUsd * this.solPerUsd * LAMPORTS_PER_SOL));
    return BigInt(Math.round(amountUsd * 10 ** USDC_DECIMALS));
  }

  displayAmount(amountUsd, currency) {
    return currency === 'SOL' ? `${(amountUsd * this.solPerUsd).toFixed(4)} SOL` : `${amountUsd.toFixed(2)} USDC`;
  }

  async balances(address) {
    const owner = new PublicKey(address);
    const out = { sol: 0, usdc: 0 };
    out.sol = (await this.connection.getBalance(owner)) / LAMPORTS_PER_SOL;
    const mint = this.getUsdcMint();
    if (mint) {
      try {
        const acc = await getAccount(this.connection, getAssociatedTokenAddressSync(mint, owner, true));
        out.usdc = Number(acc.amount) / 10 ** USDC_DECIMALS;
      } catch (_) {
        out.usdc = 0; // la cuenta de token aún no existe
      }
    }
    return out;
  }

  async _send(instructions, extraSigners = []) {
    const admin = this.admin;
    const tx = new Transaction().add(...instructions);
    tx.feePayer = admin.publicKey;
    return sendAndConfirmTransaction(this.connection, tx, [admin, ...extraSigners], { commitment: 'confirmed' });
  }

  /** Deja la bóveda lista para recibir: cuenta USDC o saldo mínimo de renta en SOL. */
  async ensureVault(vaultAddress, currency) {
    const vault = new PublicKey(vaultAddress);
    if (currency === 'SOL') {
      const min = await this.connection.getMinimumBalanceForRentExemption(0);
      const bal = await this.connection.getBalance(vault);
      if (bal >= min) return null;
      return this._send([SystemProgram.transfer({ fromPubkey: this.admin.publicKey, toPubkey: vault, lamports: min - bal })]);
    }
    const ata = getAssociatedTokenAddressSync(this.mint, vault, true);
    const info = await this.connection.getAccountInfo(ata);
    if (info) return null;
    return this._send([createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, ata, vault, this.mint)]);
  }

  _transferIx({ from, to, units, currency, reference, ataPayer }) {
    const ixs = [];
    let transfer;
    if (currency === 'SOL') {
      transfer = SystemProgram.transfer({ fromPubkey: from, toPubkey: to, lamports: units });
    } else {
      const mint = this.mint;
      const fromAta = getAssociatedTokenAddressSync(mint, from, true);
      const toAta = getAssociatedTokenAddressSync(mint, to, true);
      ixs.push(createAssociatedTokenAccountIdempotentInstruction(ataPayer, toAta, to, mint));
      transfer = createTransferCheckedInstruction(fromAta, mint, toAta, from, units, USDC_DECIMALS);
    }
    if (reference) transfer.keys.push({ pubkey: new PublicKey(reference), isSigner: false, isWritable: false });
    ixs.push(transfer);
    return ixs;
  }

  /** Transferencia firmada por el servidor desde una keypair (bóveda o wallet custodiada). */
  async transferFrom({ fromKeypair, to, amountUsd, currency, reference }) {
    const units = this.baseUnits(amountUsd, currency);
    if (units <= 0n) throw new Error('Monto inválido');
    if (currency === 'SOL') {
      // La cuenta de origen debe conservar el mínimo de renta.
      const min = await this.connection.getMinimumBalanceForRentExemption(0);
      const bal = BigInt(await this.connection.getBalance(fromKeypair.publicKey));
      if (bal - units < BigInt(min)) throw new Error('Saldo SOL insuficiente en la cuenta de origen');
    }
    const ixs = this._transferIx({
      from: fromKeypair.publicKey, to: new PublicKey(to), units, currency, reference, ataPayer: this.admin.publicKey,
    });
    return this._send(ixs, [fromKeypair]);
  }

  /** Acuña USDC de prueba (faucet y rendimiento simulado). */
  async mintUsdc(to, amountUsd) {
    const owner = new PublicKey(to);
    const ata = getAssociatedTokenAddressSync(this.mint, owner, true);
    return this._send([
      createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, ata, owner, this.mint),
      createMintToCheckedInstruction(this.mint, ata, this.admin.publicKey, this.baseUnits(amountUsd, 'USDC'), USDC_DECIMALS),
    ]);
  }

  async sendSolFromAdmin(to, sol) {
    return this._send([
      SystemProgram.transfer({ fromPubkey: this.admin.publicKey, toPubkey: new PublicKey(to), lamports: Math.round(sol * LAMPORTS_PER_SOL) }),
    ]);
  }

  /** Aporta al bote el rendimiento simulado desde la tesorería del servidor. */
  async topUpVault(vaultAddress, amountUsd, currency) {
    if (amountUsd <= 0) return null;
    if (currency === 'SOL') return this.sendSolFromAdmin(vaultAddress, amountUsd * this.solPerUsd);
    return this.mintUsdc(vaultAddress, amountUsd);
  }

  /** Transacción sin firmar para que la wallet del usuario pague su cuota (él paga la comisión). */
  async buildDepositTx({ payer, vault, amountUsd, currency, reference }) {
    const payerKey = new PublicKey(payer);
    const ixs = this._transferIx({
      from: payerKey, to: new PublicKey(vault), units: this.baseUnits(amountUsd, currency), currency, reference, ataPayer: payerKey,
    });
    const tx = new Transaction().add(...ixs);
    tx.feePayer = payerKey;
    tx.recentBlockhash = (await this.connection.getLatestBlockhash('confirmed')).blockhash;
    return tx.serialize({ requireAllSignatures: false, verifySignatures: false }).toString('base64');
  }

  /** URL de Solana Pay (transfer request) para pagar desde cualquier wallet compatible. */
  payUrl({ vault, amountUsd, currency, reference, label, message }) {
    const params = new URLSearchParams();
    params.set('amount', currency === 'SOL' ? (amountUsd * this.solPerUsd).toFixed(6).replace(/0+$/, '').replace(/\.$/, '') : amountUsd.toFixed(2));
    if (currency !== 'SOL') params.set('spl-token', this.mint.toBase58());
    params.set('reference', reference);
    params.set('label', label);
    params.set('message', message);
    return `solana:${vault}?${params.toString().replace(/\+/g, '%20')}`;
  }

  async findReference(reference) {
    const sigs = await this.connection.getSignaturesForAddress(new PublicKey(reference), { limit: 5 }, 'confirmed');
    const ok = sigs.find((s) => !s.err);
    return ok ? ok.signature : null;
  }

  get programId() {
    return P.getProgramId();
  }

  programAddresses(code) {
    const { potAddress, vaultAddress, programId } = P.potAddresses(code);
    return { potAddress: potAddress.toBase58(), vaultAddress: vaultAddress.toBase58(), programId: programId.toBase58() };
  }

  /** Inicializa el Pot PDA en el contrato inteligente y prepara la ATA de la bóveda si es USDC. */
  async ensureProgramPot({ code, creator, amountUsd, penalty, currency }) {
    const { potAddress, vaultAddress } = P.potAddresses(code);
    const ixs = [];
    const potInfo = await this.connection.getAccountInfo(potAddress);
    if (!potInfo) {
      ixs.push(P.initializePotIx({
        payer: this.admin.publicKey,
        authority: this.admin.publicKey,
        creator,
        code,
        mint: currency === 'SOL' ? null : this.mint,
        quotaUnits: this.baseUnits(amountUsd, currency),
        penaltyBps: Math.round(Number(penalty) * 10_000),
      }));
    }
    if (currency !== 'SOL') {
      const vaultAta = getAssociatedTokenAddressSync(this.mint, vaultAddress, true);
      const ataInfo = await this.connection.getAccountInfo(vaultAta);
      if (!ataInfo) {
        ixs.push(createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, vaultAta, vaultAddress, this.mint));
      }
    }
    if (!ixs.length) return null;
    return this._send(ixs);
  }

  /** TX sin firmar para wallet externa (Phantom/Solflare) ejecutando `Deposit` del contrato. */
  async buildProgramDepositTx({ payer, code, currency, reference }) {
    const payerKey = new PublicKey(payer);
    const mint = currency === 'SOL' ? null : this.mint;
    const { vaultAddress } = P.potAddresses(code);
    const ixs = [];
    if (mint) {
      const vaultAta = getAssociatedTokenAddressSync(mint, vaultAddress, true);
      ixs.push(createAssociatedTokenAccountIdempotentInstruction(payerKey, vaultAta, vaultAddress, mint));
    }
    ixs.push(P.depositIx({ rentPayer: payerKey, memberWallet: payerKey, code, mint, reference }));
    const tx = new Transaction().add(...ixs);
    tx.feePayer = payerKey;
    tx.recentBlockhash = (await this.connection.getLatestBlockhash('confirmed')).blockhash;
    return tx.serialize({ requireAllSignatures: false, verifySignatures: false }).toString('base64');
  }

  /** Depósito custodiado ejecutando `Deposit` del contrato; el servidor paga comisión y renta (Gas $0). */
  async depositCustodialToProgram({ memberKeypair, code, currency, reference }) {
    const mint = currency === 'SOL' ? null : this.mint;
    const { vaultAddress } = P.potAddresses(code);
    const ixs = [];
    if (mint) {
      const vaultAta = getAssociatedTokenAddressSync(mint, vaultAddress, true);
      ixs.push(createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, vaultAta, vaultAddress, mint));
    }
    ixs.push(P.depositIx({
      rentPayer: this.admin.publicKey,
      memberWallet: memberKeypair.publicKey,
      code,
      mint,
      reference,
    }));
    return this._send(ixs, [memberKeypair]);
  }

  async recordExternalDeposit({ code, memberAddress, currency }) {
    return this._send([
      P.recordExternalDepositIx({
        authority: this.admin.publicKey,
        memberWallet: memberAddress,
        code,
        mint: currency === 'SOL' ? null : this.mint,
      }),
    ]);
  }

  async checkInProgram({ code, memberAddress }) {
    return this._send([
      P.checkInIx({ authority: this.admin.publicKey, code, memberWallet: memberAddress }),
    ]);
  }

  async cancelAndRefundProgram({ code, memberAddress, currency, reference }) {
    const mint = currency === 'SOL' ? null : this.mint;
    const ixs = [];
    if (mint) {
      const memberKey = new PublicKey(memberAddress);
      const memberAta = getAssociatedTokenAddressSync(mint, memberKey, true);
      ixs.push(createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, memberAta, memberKey, mint));
    }
    ixs.push(P.cancelAndRefundIx({
      authority: this.admin.publicKey, code, memberWallet: memberAddress, mint, reference,
    }));
    return this._send(ixs);
  }

  async payExpenseProgram({ code, recipientAddress, amountUsd, currency, reference }) {
    const mint = currency === 'SOL' ? null : this.mint;
    const ixs = [];
    if (mint) {
      const recipientKey = new PublicKey(recipientAddress);
      const recipientAta = getAssociatedTokenAddressSync(mint, recipientKey, true);
      ixs.push(createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, recipientAta, recipientKey, mint));
    }
    ixs.push(P.payExpenseIx({
      authority: this.admin.publicKey,
      code,
      recipient: recipientAddress,
      mint,
      amountUnits: this.baseUnits(amountUsd, currency),
      reference,
    }));
    return this._send(ixs);
  }

  async settleMemberProgram({ code, memberAddress, amountUsd, currency, reference }) {
    const mint = currency === 'SOL' ? null : this.mint;
    const ixs = [];
    if (mint) {
      const memberKey = new PublicKey(memberAddress);
      const memberAta = getAssociatedTokenAddressSync(mint, memberKey, true);
      ixs.push(createAssociatedTokenAccountIdempotentInstruction(this.admin.publicKey, memberAta, memberKey, mint));
    }
    ixs.push(P.settleMemberIx({
      authority: this.admin.publicKey,
      code,
      memberWallet: memberAddress,
      mint,
      amountUnits: this.baseUnits(amountUsd, currency),
      reference,
    }));
    return this._send(ixs);
  }

  /** Comprueba en la cadena que `signature` transfirió al menos el monto a la bóveda con esa reference. */
  async verifyDeposit({ signature, vault, amountUsd, currency, reference }) {
    let tx = null;
    for (let i = 0; i < 6 && !tx; i++) {
      tx = await this.connection.getParsedTransaction(signature, { commitment: 'confirmed', maxSupportedTransactionVersion: 0 });
      if (!tx) await sleep(1500);
    }
    if (!tx) return { ok: false, error: 'La transacción aún no aparece en la red. Reintenta en unos segundos.' };
    if (tx.meta?.err) return { ok: false, error: 'La transacción falló en la red' };
    const keys = tx.transaction.message.accountKeys.map((k) => k.pubkey.toBase58());
    if (reference && !keys.includes(reference)) return { ok: false, error: 'La transacción no corresponde a este cobro' };
    const expected = this.baseUnits(amountUsd, currency);
    let received = 0n;
    if (currency === 'SOL') {
      const idx = keys.indexOf(vault);
      if (idx < 0) return { ok: false, error: 'La transacción no envía fondos a la bóveda' };
      received = BigInt(tx.meta.postBalances[idx] - tx.meta.preBalances[idx]);
    } else {
      const mint = this.mint.toBase58();
      const match = (b) => b.owner === vault && b.mint === mint;
      const post = (tx.meta.postTokenBalances || []).find(match);
      const pre = (tx.meta.preTokenBalances || []).find(match);
      received = BigInt(post?.uiTokenAmount.amount || '0') - BigInt(pre?.uiTokenAmount.amount || '0');
    }
    if (received < expected) return { ok: false, error: 'El monto recibido es menor a la cuota' };
    return { ok: true, payer: keys[0] };
  }
}

module.exports = { Chain, USDC_DECIMALS };
