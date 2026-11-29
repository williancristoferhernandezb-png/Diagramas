// Cliente Node (@solana/web3.js) para el smart contract `pernil-vault` desplegado en Solana Devnet.
// Construye PDAs determinísticas (pot, vault, member) e instrucciones binarias sin dependencias externas.

const { PublicKey, TransactionInstruction, SystemProgram } = require('@solana/web3.js');
const { getAssociatedTokenAddressSync, TOKEN_PROGRAM_ID } = require('@solana/spl-token');

const DEFAULT_PROGRAM_ID = '6HWRgTinfTMoxXHEV7RmdvFdYG7QtfeqajGCdqTi6eRB';
const ZERO_PUBKEY = new PublicKey(new Uint8Array(32));

function getProgramId() {
  return new PublicKey((process.env.PERNIL_PROGRAM_ID || DEFAULT_PROGRAM_ID).trim());
}

function codeBytes(code) {
  const clean = String(code || '').trim().toUpperCase();
  if (!/^[A-Z0-9]{6}$/.test(clean)) throw new Error(`Código de bote inválido para PDA: ${code}`);
  return Buffer.from(clean, 'ascii');
}

function potPda(code, programId = getProgramId()) {
  const [address, bump] = PublicKey.findProgramAddressSync([Buffer.from('pot'), codeBytes(code)], programId);
  return { address, bump };
}

function vaultPda(potAddress, programId = getProgramId()) {
  const pot = typeof potAddress === 'string' ? new PublicKey(potAddress) : potAddress;
  const [address, bump] = PublicKey.findProgramAddressSync([Buffer.from('vault'), pot.toBuffer()], programId);
  return { address, bump };
}

function memberPda(potAddress, walletAddress, programId = getProgramId()) {
  const pot = typeof potAddress === 'string' ? new PublicKey(potAddress) : potAddress;
  const wallet = typeof walletAddress === 'string' ? new PublicKey(walletAddress) : walletAddress;
  const [address, bump] = PublicKey.findProgramAddressSync([Buffer.from('member'), pot.toBuffer(), wallet.toBuffer()], programId);
  return { address, bump };
}

function potAddresses(code, programId = getProgramId()) {
  const { address: potAddress } = potPda(code, programId);
  const { address: vaultAddress } = vaultPda(potAddress, programId);
  return { potAddress, vaultAddress, programId };
}

function u64LE(n) {
  const buf = Buffer.alloc(8);
  buf.writeBigUInt64LE(BigInt(n), 0);
  return buf;
}

function u16LE(n) {
  const buf = Buffer.alloc(2);
  buf.writeUInt16LE(Number(n), 0);
  return buf;
}

function initializePotIx({ payer, authority, creator, code, mint, quotaUnits, penaltyBps, programId = getProgramId() }) {
  const { potAddress, vaultAddress } = potAddresses(code, programId);
  const mintKey = mint ? new PublicKey(mint) : ZERO_PUBKEY;
  const data = Buffer.concat([
    Buffer.from([0]),
    codeBytes(code),
    mintKey.toBuffer(),
    u64LE(quotaUnits),
    u16LE(penaltyBps),
  ]);
  return new TransactionInstruction({
    programId,
    keys: [
      { pubkey: new PublicKey(payer), isSigner: true, isWritable: true },
      { pubkey: new PublicKey(authority), isSigner: true, isWritable: false },
      { pubkey: new PublicKey(creator), isSigner: false, isWritable: false },
      { pubkey: potAddress, isSigner: false, isWritable: true },
      { pubkey: vaultAddress, isSigner: false, isWritable: true },
      { pubkey: SystemProgram.programId, isSigner: false, isWritable: false },
    ],
    data,
  });
}

function depositIx({ rentPayer, memberWallet, code, mint, reference, programId = getProgramId() }) {
  const memberKey = new PublicKey(memberWallet);
  const { potAddress, vaultAddress } = potAddresses(code, programId);
  const { address: memberAcc } = memberPda(potAddress, memberKey, programId);
  const keys = [
    { pubkey: new PublicKey(rentPayer), isSigner: true, isWritable: true },
    { pubkey: memberKey, isSigner: true, isWritable: true },
    { pubkey: potAddress, isSigner: false, isWritable: true },
    { pubkey: memberAcc, isSigner: false, isWritable: true },
    { pubkey: vaultAddress, isSigner: false, isWritable: true },
    { pubkey: SystemProgram.programId, isSigner: false, isWritable: false },
  ];
  if (mint) {
    const mintKey = new PublicKey(mint);
    keys.push(
      { pubkey: mintKey, isSigner: false, isWritable: false },
      { pubkey: getAssociatedTokenAddressSync(mintKey, memberKey, true), isSigner: false, isWritable: true },
      { pubkey: getAssociatedTokenAddressSync(mintKey, vaultAddress, true), isSigner: false, isWritable: true },
      { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },
    );
  }
  if (reference) keys.push({ pubkey: new PublicKey(reference), isSigner: false, isWritable: false });
  return new TransactionInstruction({ programId, keys, data: Buffer.from([1]) });
}

function checkInIx({ authority, code, memberWallet, programId = getProgramId() }) {
  const { potAddress } = potAddresses(code, programId);
  const { address: memberAcc } = memberPda(potAddress, memberWallet, programId);
  return new TransactionInstruction({
    programId,
    keys: [
      { pubkey: new PublicKey(authority), isSigner: true, isWritable: false },
      { pubkey: potAddress, isSigner: false, isWritable: true },
      { pubkey: memberAcc, isSigner: false, isWritable: true },
    ],
    data: Buffer.from([2]),
  });
}

function cancelAndRefundIx({ authority, code, memberWallet, mint, reference, programId = getProgramId() }) {
  const memberKey = new PublicKey(memberWallet);
  const { potAddress, vaultAddress } = potAddresses(code, programId);
  const { address: memberAcc } = memberPda(potAddress, memberKey, programId);
  const keys = [
    { pubkey: new PublicKey(authority), isSigner: true, isWritable: false },
    { pubkey: potAddress, isSigner: false, isWritable: true },
    { pubkey: memberAcc, isSigner: false, isWritable: true },
    { pubkey: vaultAddress, isSigner: false, isWritable: true },
    { pubkey: memberKey, isSigner: false, isWritable: true },
    { pubkey: SystemProgram.programId, isSigner: false, isWritable: false },
  ];
  if (mint) {
    const mintKey = new PublicKey(mint);
    keys.push(
      { pubkey: mintKey, isSigner: false, isWritable: false },
      { pubkey: getAssociatedTokenAddressSync(mintKey, vaultAddress, true), isSigner: false, isWritable: true },
      { pubkey: getAssociatedTokenAddressSync(mintKey, memberKey, true), isSigner: false, isWritable: true },
      { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },
    );
  }
  if (reference) keys.push({ pubkey: new PublicKey(reference), isSigner: false, isWritable: false });
  return new TransactionInstruction({ programId, keys, data: Buffer.from([3]) });
}

function payExpenseIx({ authority, code, recipient, mint, amountUnits, reference, programId = getProgramId() }) {
  const recipientKey = new PublicKey(recipient);
  const { potAddress, vaultAddress } = potAddresses(code, programId);
  const keys = [
    { pubkey: new PublicKey(authority), isSigner: true, isWritable: false },
    { pubkey: potAddress, isSigner: false, isWritable: true },
    { pubkey: vaultAddress, isSigner: false, isWritable: true },
    { pubkey: recipientKey, isSigner: false, isWritable: true },
    { pubkey: SystemProgram.programId, isSigner: false, isWritable: false },
  ];
  if (mint) {
    const mintKey = new PublicKey(mint);
    keys.push(
      { pubkey: mintKey, isSigner: false, isWritable: false },
      { pubkey: getAssociatedTokenAddressSync(mintKey, vaultAddress, true), isSigner: false, isWritable: true },
      { pubkey: getAssociatedTokenAddressSync(mintKey, recipientKey, true), isSigner: false, isWritable: true },
      { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },
    );
  }
  if (reference) keys.push({ pubkey: new PublicKey(reference), isSigner: false, isWritable: false });
  return new TransactionInstruction({
    programId,
    keys,
    data: Buffer.concat([Buffer.from([4]), u64LE(amountUnits)]),
  });
}

function settleMemberIx({ authority, code, memberWallet, mint, amountUnits, reference, programId = getProgramId() }) {
  const memberKey = new PublicKey(memberWallet);
  const { potAddress, vaultAddress } = potAddresses(code, programId);
  const { address: memberAcc } = memberPda(potAddress, memberKey, programId);
  const keys = [
    { pubkey: new PublicKey(authority), isSigner: true, isWritable: false },
    { pubkey: potAddress, isSigner: false, isWritable: true },
    { pubkey: memberAcc, isSigner: false, isWritable: true },
    { pubkey: vaultAddress, isSigner: false, isWritable: true },
    { pubkey: memberKey, isSigner: false, isWritable: true },
    { pubkey: SystemProgram.programId, isSigner: false, isWritable: false },
  ];
  if (mint) {
    const mintKey = new PublicKey(mint);
    keys.push(
      { pubkey: mintKey, isSigner: false, isWritable: false },
      { pubkey: getAssociatedTokenAddressSync(mintKey, vaultAddress, true), isSigner: false, isWritable: true },
      { pubkey: getAssociatedTokenAddressSync(mintKey, memberKey, true), isSigner: false, isWritable: true },
      { pubkey: TOKEN_PROGRAM_ID, isSigner: false, isWritable: false },
    );
  }
  if (reference) keys.push({ pubkey: new PublicKey(reference), isSigner: false, isWritable: false });
  return new TransactionInstruction({
    programId,
    keys,
    data: Buffer.concat([Buffer.from([5]), u64LE(amountUnits)]),
  });
}

function recordExternalDepositIx({ authority, memberWallet, code, mint, programId = getProgramId() }) {
  const memberKey = new PublicKey(memberWallet);
  const { potAddress, vaultAddress } = potAddresses(code, programId);
  const { address: memberAcc } = memberPda(potAddress, memberKey, programId);
  const keys = [
    { pubkey: new PublicKey(authority), isSigner: true, isWritable: true },
    { pubkey: memberKey, isSigner: false, isWritable: false },
    { pubkey: potAddress, isSigner: false, isWritable: true },
    { pubkey: memberAcc, isSigner: false, isWritable: true },
    { pubkey: vaultAddress, isSigner: false, isWritable: false },
    { pubkey: SystemProgram.programId, isSigner: false, isWritable: false },
  ];
  if (mint) {
    keys.push({
      pubkey: getAssociatedTokenAddressSync(new PublicKey(mint), vaultAddress, true),
      isSigner: false,
      isWritable: false,
    });
  }
  return new TransactionInstruction({ programId, keys, data: Buffer.from([6]) });
}

function decodePotState(data) {
  if (!data || data.length < 129 || data.subarray(0, 8).toString('ascii') !== 'PERNILPT') return null;
  const mint = new PublicKey(data.subarray(74, 106));
  return {
    bump: data[8],
    vaultBump: data[9],
    authority: new PublicKey(data.subarray(10, 42)).toBase58(),
    creator: new PublicKey(data.subarray(42, 74)).toBase58(),
    mint: mint.equals(ZERO_PUBKEY) ? null : mint.toBase58(),
    code: data.subarray(106, 112).toString('ascii'),
    quota: data.readBigUInt64LE(112),
    penaltyBps: data.readUInt16LE(120),
    paidCount: data.readUInt16LE(122),
    attendedCount: data.readUInt16LE(124),
    flakedCount: data.readUInt16LE(126),
    settled: data[128] !== 0,
  };
}

function decodeMemberState(data) {
  if (!data || data.length < 82 || data.subarray(0, 8).toString('ascii') !== 'PERNILMB') return null;
  return {
    bump: data[8],
    pot: new PublicKey(data.subarray(9, 41)).toBase58(),
    wallet: new PublicKey(data.subarray(41, 73)).toBase58(),
    deposited: data.readBigUInt64LE(73),
    status: data[81],
  };
}

module.exports = {
  DEFAULT_PROGRAM_ID,
  ZERO_PUBKEY,
  getProgramId,
  potPda,
  vaultPda,
  memberPda,
  potAddresses,
  initializePotIx,
  depositIx,
  checkInIx,
  cancelAndRefundIx,
  payExpenseIx,
  settleMemberIx,
  recordExternalDepositIx,
  decodePotState,
  decodeMemberState,
};
