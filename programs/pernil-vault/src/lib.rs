use solana_program::{
    account_info::{next_account_info, AccountInfo},
    entrypoint,
    entrypoint::ProgramResult,
    instruction::{AccountMeta, Instruction},
    msg,
    program::{invoke, invoke_signed},
    program_error::ProgramError,
    pubkey::Pubkey,
    rent::Rent,
    system_instruction,
    system_program,
    sysvar::Sysvar,
};

#[cfg(not(feature = "no-entrypoint"))]
entrypoint!(process_instruction);

/// Official SPL Token program ID (`TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA`).
pub const SPL_TOKEN_PROGRAM_ID: Pubkey =
    solana_program::pubkey!("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA");

pub const USDC_DECIMALS: u8 = 6;
pub const POT_MAGIC: [u8; 8] = *b"PERNILPT";
pub const MEMBER_MAGIC: [u8; 8] = *b"PERNILMB";
pub const POT_SIZE: usize = 129;
pub const MEMBER_SIZE: usize = 82;

#[repr(u8)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MemberStatus {
    Invited = 0,
    Paid = 1,
    Attended = 2,
    Flaked = 3,
    Settled = 4,
}

impl MemberStatus {
    fn from_u8(v: u8) -> Result<Self, ProgramError> {
        match v {
            0 => Ok(Self::Invited),
            1 => Ok(Self::Paid),
            2 => Ok(Self::Attended),
            3 => Ok(Self::Flaked),
            4 => Ok(Self::Settled),
            _ => Err(ProgramError::InvalidAccountData),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PotState {
    pub bump: u8,
    pub vault_bump: u8,
    pub authority: Pubkey,
    pub creator: Pubkey,
    pub mint: Pubkey,
    pub code: [u8; 6],
    pub quota: u64,
    pub penalty_bps: u16,
    pub paid_count: u16,
    pub attended_count: u16,
    pub flaked_count: u16,
    pub settled: bool,
}

impl PotState {
    pub fn unpack(data: &[u8]) -> Result<Self, ProgramError> {
        if data.len() < POT_SIZE || data[0..8] != POT_MAGIC {
            return Err(ProgramError::InvalidAccountData);
        }
        Ok(Self {
            bump: data[8],
            vault_bump: data[9],
            authority: Pubkey::new_from_array(data[10..42].try_into().unwrap()),
            creator: Pubkey::new_from_array(data[42..74].try_into().unwrap()),
            mint: Pubkey::new_from_array(data[74..106].try_into().unwrap()),
            code: data[106..112].try_into().unwrap(),
            quota: u64::from_le_bytes(data[112..120].try_into().unwrap()),
            penalty_bps: u16::from_le_bytes(data[120..122].try_into().unwrap()),
            paid_count: u16::from_le_bytes(data[122..124].try_into().unwrap()),
            attended_count: u16::from_le_bytes(data[124..126].try_into().unwrap()),
            flaked_count: u16::from_le_bytes(data[126..128].try_into().unwrap()),
            settled: data[128] != 0,
        })
    }

    pub fn pack(&self, dst: &mut [u8]) -> Result<(), ProgramError> {
        if dst.len() < POT_SIZE {
            return Err(ProgramError::AccountDataTooSmall);
        }
        dst[0..8].copy_from_slice(&POT_MAGIC);
        dst[8] = self.bump;
        dst[9] = self.vault_bump;
        dst[10..42].copy_from_slice(self.authority.as_ref());
        dst[42..74].copy_from_slice(self.creator.as_ref());
        dst[74..106].copy_from_slice(self.mint.as_ref());
        dst[106..112].copy_from_slice(&self.code);
        dst[112..120].copy_from_slice(&self.quota.to_le_bytes());
        dst[120..122].copy_from_slice(&self.penalty_bps.to_le_bytes());
        dst[122..124].copy_from_slice(&self.paid_count.to_le_bytes());
        dst[124..126].copy_from_slice(&self.attended_count.to_le_bytes());
        dst[126..128].copy_from_slice(&self.flaked_count.to_le_bytes());
        dst[128] = u8::from(self.settled);
        Ok(())
    }

    pub fn is_native_sol(&self) -> bool {
        self.mint == Pubkey::default()
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MemberState {
    pub bump: u8,
    pub pot: Pubkey,
    pub wallet: Pubkey,
    pub deposited: u64,
    pub status: MemberStatus,
}

impl MemberState {
    pub fn unpack(data: &[u8]) -> Result<Self, ProgramError> {
        if data.len() < MEMBER_SIZE || data[0..8] != MEMBER_MAGIC {
            return Err(ProgramError::InvalidAccountData);
        }
        Ok(Self {
            bump: data[8],
            pot: Pubkey::new_from_array(data[9..41].try_into().unwrap()),
            wallet: Pubkey::new_from_array(data[41..73].try_into().unwrap()),
            deposited: u64::from_le_bytes(data[73..81].try_into().unwrap()),
            status: MemberStatus::from_u8(data[81])?,
        })
    }

    pub fn pack(&self, dst: &mut [u8]) -> Result<(), ProgramError> {
        if dst.len() < MEMBER_SIZE {
            return Err(ProgramError::AccountDataTooSmall);
        }
        dst[0..8].copy_from_slice(&MEMBER_MAGIC);
        dst[8] = self.bump;
        dst[9..41].copy_from_slice(self.pot.as_ref());
        dst[41..73].copy_from_slice(self.wallet.as_ref());
        dst[73..81].copy_from_slice(&self.deposited.to_le_bytes());
        dst[81] = self.status as u8;
        Ok(())
    }
}

/// Custom error codes returned by `pernil-vault`.
#[repr(u32)]
pub enum PernilError {
    AlreadyInitialized = 1,
    InvalidPda = 2,
    Unauthorized = 3,
    PotSettled = 4,
    InvalidAmount = 5,
    InvalidPenalty = 6,
    AlreadyPaid = 7,
    NotPaid = 8,
    AlreadySettled = 9,
    InsufficientVaultBalance = 10,
}

impl From<PernilError> for ProgramError {
    fn from(e: PernilError) -> Self {
        ProgramError::Custom(e as u32)
    }
}

pub fn pot_pda(program_id: &Pubkey, code: &[u8; 6]) -> (Pubkey, u8) {
    Pubkey::find_program_address(&[b"pot", code], program_id)
}

pub fn vault_pda(program_id: &Pubkey, pot: &Pubkey) -> (Pubkey, u8) {
    Pubkey::find_program_address(&[b"vault", pot.as_ref()], program_id)
}

pub fn member_pda(program_id: &Pubkey, pot: &Pubkey, wallet: &Pubkey) -> (Pubkey, u8) {
    Pubkey::find_program_address(&[b"member", pot.as_ref(), wallet.as_ref()], program_id)
}

pub fn compute_cancel_refund(deposited: u64, penalty_bps: u16) -> u64 {
    let keep = 10_000u128.saturating_sub(penalty_bps as u128);
    ((deposited as u128 * keep) / 10_000u128) as u64
}

fn spl_transfer_checked_ix(
    token_program: &Pubkey,
    source_ata: &Pubkey,
    mint: &Pubkey,
    dest_ata: &Pubkey,
    authority: &Pubkey,
    amount: u64,
    decimals: u8,
) -> Instruction {
    let mut data = Vec::with_capacity(10);
    data.push(12u8); // SPL Token TransferChecked
    data.extend_from_slice(&amount.to_le_bytes());
    data.push(decimals);
    Instruction {
        program_id: *token_program,
        accounts: vec![
            AccountMeta::new(*source_ata, false),
            AccountMeta::new_readonly(*mint, false),
            AccountMeta::new(*dest_ata, false),
            AccountMeta::new_readonly(*authority, true),
        ],
        data,
    }
}

fn require_signer(acc: &AccountInfo) -> ProgramResult {
    if !acc.is_signer {
        return Err(ProgramError::MissingRequiredSignature);
    }
    Ok(())
}

fn require_system_program(acc: &AccountInfo) -> ProgramResult {
    if acc.key != &system_program::id() {
        return Err(ProgramError::IncorrectProgramId);
    }
    Ok(())
}

fn load_pot(program_id: &Pubkey, pot_acc: &AccountInfo) -> Result<PotState, ProgramError> {
    if pot_acc.owner != program_id {
        return Err(ProgramError::IncorrectProgramId);
    }
    let data = pot_acc.try_borrow_data()?;
    PotState::unpack(&data)
}

fn save_pot(pot_acc: &AccountInfo, pot: &PotState) -> ProgramResult {
    let mut data = pot_acc.try_borrow_mut_data()?;
    pot.pack(&mut data)
}

fn ensure_pda_account<'a>(
    program_id: &Pubkey,
    payer: &AccountInfo<'a>,
    target: &AccountInfo<'a>,
    system_prog: &AccountInfo<'a>,
    seeds: &[&[u8]],
    space: usize,
) -> ProgramResult {
    if target.data_is_empty() && target.lamports() == 0 {
        let rent = Rent::get()?;
        let lamports = rent.minimum_balance(space);
        invoke_signed(
            &system_instruction::create_account(
                payer.key,
                target.key,
                lamports,
                space as u64,
                program_id,
            ),
            &[payer.clone(), target.clone(), system_prog.clone()],
            &[seeds],
        )?;
    } else {
        if target.owner != program_id || target.data_len() < space {
            return Err(ProgramError::InvalidAccountData);
        }
    }
    Ok(())
}

fn read_spl_token_amount(token_acc: &AccountInfo, expected_mint: &Pubkey, expected_owner: &Pubkey) -> Result<u64, ProgramError> {
    if token_acc.owner != &SPL_TOKEN_PROGRAM_ID {
        return Err(ProgramError::IncorrectProgramId);
    }
    let data = token_acc.try_borrow_data()?;
    if data.len() < 72 {
        return Err(ProgramError::InvalidAccountData);
    }
    if &data[0..32] != expected_mint.as_ref() || &data[32..64] != expected_owner.as_ref() {
        return Err(ProgramError::InvalidAccountData);
    }
    Ok(u64::from_le_bytes(data[64..72].try_into().unwrap()))
}

pub fn process_instruction(
    program_id: &Pubkey,
    accounts: &[AccountInfo],
    instruction_data: &[u8],
) -> ProgramResult {
    let (&tag, rest) = instruction_data
        .split_first()
        .ok_or(ProgramError::InvalidInstructionData)?;

    match tag {
        0 => process_initialize_pot(program_id, accounts, rest),
        1 => process_deposit(program_id, accounts),
        2 => process_check_in(program_id, accounts),
        3 => process_cancel_and_refund(program_id, accounts),
        4 => process_pay_expense(program_id, accounts, rest),
        5 => process_settle_member(program_id, accounts, rest),
        6 => process_record_external_deposit(program_id, accounts),
        _ => Err(ProgramError::InvalidInstructionData),
    }
}

/// 0: InitializePot { code: [u8; 6], mint: Pubkey, quota: u64, penalty_bps: u16 }
fn process_initialize_pot(program_id: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> ProgramResult {
    if data.len() < 48 {
        return Err(ProgramError::InvalidInstructionData);
    }
    let code: [u8; 6] = data[0..6].try_into().unwrap();
    if !code.iter().all(|b| b.is_ascii_uppercase() || b.is_ascii_digit()) {
        return Err(ProgramError::InvalidInstructionData);
    }
    let mint = Pubkey::new_from_array(data[6..38].try_into().unwrap());
    let quota = u64::from_le_bytes(data[38..46].try_into().unwrap());
    let penalty_bps = u16::from_le_bytes(data[46..48].try_into().unwrap());
    if quota == 0 {
        return Err(PernilError::InvalidAmount.into());
    }
    if penalty_bps > 10_000 {
        return Err(PernilError::InvalidPenalty.into());
    }

    let iter = &mut accounts.iter();
    let payer = next_account_info(iter)?;
    let authority = next_account_info(iter)?;
    let creator = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let vault_acc = next_account_info(iter)?;
    let system_prog = next_account_info(iter)?;

    require_signer(payer)?;
    require_signer(authority)?;
    require_system_program(system_prog)?;

    let (expected_pot, pot_bump) = pot_pda(program_id, &code);
    if pot_acc.key != &expected_pot {
        return Err(PernilError::InvalidPda.into());
    }
    if !pot_acc.data_is_empty() {
        return Err(PernilError::AlreadyInitialized.into());
    }
    let (expected_vault, vault_bump) = vault_pda(program_id, pot_acc.key);
    if vault_acc.key != &expected_vault {
        return Err(PernilError::InvalidPda.into());
    }

    let rent = Rent::get()?;
    let pot_lamports = rent.minimum_balance(POT_SIZE);
    invoke_signed(
        &system_instruction::create_account(
            payer.key,
            pot_acc.key,
            pot_lamports,
            POT_SIZE as u64,
            program_id,
        ),
        &[payer.clone(), pot_acc.clone(), system_prog.clone()],
        &[&[b"pot", &code, &[pot_bump]]],
    )?;

    // Ensure vault PDA has rent-exempt minimum so SOL payouts never breach rent.
    let min_vault = rent.minimum_balance(0);
    if vault_acc.lamports() < min_vault {
        let diff = min_vault - vault_acc.lamports();
        invoke(
            &system_instruction::transfer(payer.key, vault_acc.key, diff),
            &[payer.clone(), vault_acc.clone(), system_prog.clone()],
        )?;
    }

    let pot = PotState {
        bump: pot_bump,
        vault_bump,
        authority: *authority.key,
        creator: *creator.key,
        mint,
        code,
        quota,
        penalty_bps,
        paid_count: 0,
        attended_count: 0,
        flaked_count: 0,
        settled: false,
    };
    save_pot(pot_acc, &pot)?;
    msg!("Pernil: pot initialized");
    Ok(())
}

/// 1: Deposit (accounts[0] = rent_payer signer, accounts[1] = member_wallet signer)
fn process_deposit(program_id: &Pubkey, accounts: &[AccountInfo]) -> ProgramResult {
    let iter = &mut accounts.iter();
    let rent_payer = next_account_info(iter)?;
    let member_wallet = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let member_acc = next_account_info(iter)?;
    let vault_acc = next_account_info(iter)?;
    let system_prog = next_account_info(iter)?;

    require_signer(rent_payer)?;
    require_signer(member_wallet)?;
    require_system_program(system_prog)?;

    let mut pot = load_pot(program_id, pot_acc)?;
    if pot.settled {
        return Err(PernilError::PotSettled.into());
    }

    let (expected_vault, _) = vault_pda(program_id, pot_acc.key);
    if vault_acc.key != &expected_vault {
        return Err(PernilError::InvalidPda.into());
    }
    let (expected_member, member_bump) = member_pda(program_id, pot_acc.key, member_wallet.key);
    if member_acc.key != &expected_member {
        return Err(PernilError::InvalidPda.into());
    }

    let seeds: &[&[u8]] = &[
        b"member",
        pot_acc.key.as_ref(),
        member_wallet.key.as_ref(),
        &[member_bump],
    ];
    ensure_pda_account(program_id, rent_payer, member_acc, system_prog, seeds, MEMBER_SIZE)?;

    let existing = if member_acc.try_borrow_data()?[0..8] == MEMBER_MAGIC {
        Some(MemberState::unpack(&member_acc.try_borrow_data()?)?)
    } else {
        None
    };
    if let Some(m) = existing {
        if m.status != MemberStatus::Invited {
            return Err(PernilError::AlreadyPaid.into());
        }
    }

    if pot.is_native_sol() {
        invoke(
            &system_instruction::transfer(member_wallet.key, vault_acc.key, pot.quota),
            &[member_wallet.clone(), vault_acc.clone(), system_prog.clone()],
        )?;
    } else {
        let mint_acc = next_account_info(iter)?;
        let payer_ata = next_account_info(iter)?;
        let vault_ata = next_account_info(iter)?;
        let token_prog = next_account_info(iter)?;
        if mint_acc.key != &pot.mint || token_prog.key != &SPL_TOKEN_PROGRAM_ID {
            return Err(ProgramError::InvalidAccountData);
        }
        let ix = spl_transfer_checked_ix(
            token_prog.key,
            payer_ata.key,
            mint_acc.key,
            vault_ata.key,
            member_wallet.key,
            pot.quota,
            USDC_DECIMALS,
        );
        invoke(
            &ix,
            &[
                payer_ata.clone(),
                mint_acc.clone(),
                vault_ata.clone(),
                member_wallet.clone(),
                token_prog.clone(),
            ],
        )?;
    }

    let member = MemberState {
        bump: member_bump,
        pot: *pot_acc.key,
        wallet: *member_wallet.key,
        deposited: pot.quota,
        status: MemberStatus::Paid,
    };
    {
        let mut mdata = member_acc.try_borrow_mut_data()?;
        member.pack(&mut mdata)?;
    }
    pot.paid_count = pot.paid_count.saturating_add(1);
    save_pot(pot_acc, &pot)?;
    msg!("Pernil: deposit confirmed");
    Ok(())
}

/// 2: CheckIn (signed by authority)
fn process_check_in(program_id: &Pubkey, accounts: &[AccountInfo]) -> ProgramResult {
    let iter = &mut accounts.iter();
    let authority = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let member_acc = next_account_info(iter)?;

    require_signer(authority)?;
    let mut pot = load_pot(program_id, pot_acc)?;
    if pot.settled {
        return Err(PernilError::PotSettled.into());
    }
    if authority.key != &pot.authority {
        return Err(PernilError::Unauthorized.into());
    }
    if member_acc.owner != program_id {
        return Err(ProgramError::IncorrectProgramId);
    }

    let mut member = MemberState::unpack(&member_acc.try_borrow_data()?)?;
    if member.pot != *pot_acc.key || member.status != MemberStatus::Paid {
        return Err(PernilError::NotPaid.into());
    }
    member.status = MemberStatus::Attended;
    {
        let mut mdata = member_acc.try_borrow_mut_data()?;
        member.pack(&mut mdata)?;
    }
    pot.paid_count = pot.paid_count.saturating_sub(1);
    pot.attended_count = pot.attended_count.saturating_add(1);
    save_pot(pot_acc, &pot)?;
    msg!("Pernil: check-in confirmed");
    Ok(())
}

fn payout_from_vault<'a>(
    pot_acc: &AccountInfo<'a>,
    vault_acc: &AccountInfo<'a>,
    recipient: &AccountInfo<'a>,
    system_prog: &AccountInfo<'a>,
    pot: &PotState,
    amount: u64,
    spl_accounts: Option<(AccountInfo<'a>, AccountInfo<'a>, AccountInfo<'a>, AccountInfo<'a>)>,
) -> ProgramResult {
    if amount == 0 {
        return Ok(());
    }
    let vault_seeds: &[&[u8]] = &[b"vault", pot_acc.key.as_ref(), &[pot.vault_bump]];
    if pot.is_native_sol() {
        let rent = Rent::get()?;
        let min_vault = rent.minimum_balance(0);
        if vault_acc.lamports().saturating_sub(amount) < min_vault {
            return Err(PernilError::InsufficientVaultBalance.into());
        }
        invoke_signed(
            &system_instruction::transfer(vault_acc.key, recipient.key, amount),
            &[vault_acc.clone(), recipient.clone(), system_prog.clone()],
            &[vault_seeds],
        )?;
    } else {
        let (mint_acc, vault_ata, recipient_ata, token_prog) =
            spl_accounts.ok_or(ProgramError::NotEnoughAccountKeys)?;
        if mint_acc.key != &pot.mint || token_prog.key != &SPL_TOKEN_PROGRAM_ID {
            return Err(ProgramError::InvalidAccountData);
        }
        let ix = spl_transfer_checked_ix(
            token_prog.key,
            vault_ata.key,
            mint_acc.key,
            recipient_ata.key,
            vault_acc.key,
            amount,
            USDC_DECIMALS,
        );
        invoke_signed(
            &ix,
            &[
                vault_ata,
                mint_acc,
                recipient_ata,
                vault_acc.clone(),
                token_prog,
            ],
            &[vault_seeds],
        )?;
    }
    Ok(())
}

/// 3: CancelAndRefund (signed by authority, computes penalty on-chain and refunds remainder)
fn process_cancel_and_refund(program_id: &Pubkey, accounts: &[AccountInfo]) -> ProgramResult {
    let iter = &mut accounts.iter();
    let authority = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let member_acc = next_account_info(iter)?;
    let vault_acc = next_account_info(iter)?;
    let member_wallet = next_account_info(iter)?;
    let system_prog = next_account_info(iter)?;

    require_signer(authority)?;
    require_system_program(system_prog)?;

    let mut pot = load_pot(program_id, pot_acc)?;
    if pot.settled {
        return Err(PernilError::PotSettled.into());
    }
    if authority.key != &pot.authority {
        return Err(PernilError::Unauthorized.into());
    }
    let (expected_vault, _) = vault_pda(program_id, pot_acc.key);
    if vault_acc.key != &expected_vault {
        return Err(PernilError::InvalidPda.into());
    }
    if member_acc.owner != program_id {
        return Err(ProgramError::IncorrectProgramId);
    }

    let mut member = MemberState::unpack(&member_acc.try_borrow_data()?)?;
    if member.pot != *pot_acc.key || member.wallet != *member_wallet.key {
        return Err(ProgramError::InvalidAccountData);
    }
    if member.status != MemberStatus::Paid {
        return Err(PernilError::NotPaid.into());
    }

    let refund = compute_cancel_refund(member.deposited, pot.penalty_bps);
    let spl = if pot.is_native_sol() {
        None
    } else {
        Some((
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
        ))
    };

    payout_from_vault(pot_acc, vault_acc, member_wallet, system_prog, &pot, refund, spl)?;

    member.status = MemberStatus::Flaked;
    {
        let mut mdata = member_acc.try_borrow_mut_data()?;
        member.pack(&mut mdata)?;
    }
    pot.paid_count = pot.paid_count.saturating_sub(1);
    pot.flaked_count = pot.flaked_count.saturating_add(1);
    save_pot(pot_acc, &pot)?;
    msg!("Pernil: member cancelled & refunded");
    Ok(())
}

/// 4: PayExpense { amount: u64 }
fn process_pay_expense(program_id: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> ProgramResult {
    if data.len() < 8 {
        return Err(ProgramError::InvalidInstructionData);
    }
    let amount = u64::from_le_bytes(data[0..8].try_into().unwrap());
    if amount == 0 {
        return Err(PernilError::InvalidAmount.into());
    }

    let iter = &mut accounts.iter();
    let authority = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let vault_acc = next_account_info(iter)?;
    let recipient = next_account_info(iter)?;
    let system_prog = next_account_info(iter)?;

    require_signer(authority)?;
    require_system_program(system_prog)?;

    let pot = load_pot(program_id, pot_acc)?;
    if pot.settled {
        return Err(PernilError::PotSettled.into());
    }
    if authority.key != &pot.authority {
        return Err(PernilError::Unauthorized.into());
    }
    let (expected_vault, _) = vault_pda(program_id, pot_acc.key);
    if vault_acc.key != &expected_vault {
        return Err(PernilError::InvalidPda.into());
    }

    let spl = if pot.is_native_sol() {
        None
    } else {
        Some((
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
        ))
    };

    payout_from_vault(pot_acc, vault_acc, recipient, system_prog, &pot, amount, spl)?;
    msg!("Pernil: expense reimbursed");
    Ok(())
}

/// 5: SettleMember { amount: u64 }
fn process_settle_member(program_id: &Pubkey, accounts: &[AccountInfo], data: &[u8]) -> ProgramResult {
    if data.len() < 8 {
        return Err(ProgramError::InvalidInstructionData);
    }
    let amount = u64::from_le_bytes(data[0..8].try_into().unwrap());

    let iter = &mut accounts.iter();
    let authority = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let member_acc = next_account_info(iter)?;
    let vault_acc = next_account_info(iter)?;
    let recipient = next_account_info(iter)?;
    let system_prog = next_account_info(iter)?;

    require_signer(authority)?;
    require_system_program(system_prog)?;

    let mut pot = load_pot(program_id, pot_acc)?;
    if authority.key != &pot.authority {
        return Err(PernilError::Unauthorized.into());
    }
    let (expected_vault, _) = vault_pda(program_id, pot_acc.key);
    if vault_acc.key != &expected_vault {
        return Err(PernilError::InvalidPda.into());
    }
    if member_acc.owner != program_id {
        return Err(ProgramError::IncorrectProgramId);
    }

    let mut member = MemberState::unpack(&member_acc.try_borrow_data()?)?;
    if member.pot != *pot_acc.key || member.wallet != *recipient.key {
        return Err(ProgramError::InvalidAccountData);
    }
    if member.status == MemberStatus::Settled {
        return Err(PernilError::AlreadySettled.into());
    }

    let spl = if pot.is_native_sol() {
        None
    } else {
        Some((
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
            next_account_info(iter)?.clone(),
        ))
    };

    payout_from_vault(pot_acc, vault_acc, recipient, system_prog, &pot, amount, spl)?;

    member.status = MemberStatus::Settled;
    {
        let mut mdata = member_acc.try_borrow_mut_data()?;
        member.pack(&mut mdata)?;
    }
    pot.settled = true;
    save_pot(pot_acc, &pot)?;
    msg!("Pernil: member settled");
    Ok(())
}

/// 6: RecordExternalDeposit (for Solana Pay QR payments verified directly into vault_pda / vault_ata)
fn process_record_external_deposit(program_id: &Pubkey, accounts: &[AccountInfo]) -> ProgramResult {
    let iter = &mut accounts.iter();
    let authority = next_account_info(iter)?;
    let member_wallet = next_account_info(iter)?;
    let pot_acc = next_account_info(iter)?;
    let member_acc = next_account_info(iter)?;
    let vault_acc = next_account_info(iter)?;
    let system_prog = next_account_info(iter)?;

    require_signer(authority)?;
    require_system_program(system_prog)?;

    let mut pot = load_pot(program_id, pot_acc)?;
    if pot.settled {
        return Err(PernilError::PotSettled.into());
    }
    if authority.key != &pot.authority {
        return Err(PernilError::Unauthorized.into());
    }

    let (expected_vault, _) = vault_pda(program_id, pot_acc.key);
    if vault_acc.key != &expected_vault {
        return Err(PernilError::InvalidPda.into());
    }
    let (expected_member, member_bump) = member_pda(program_id, pot_acc.key, member_wallet.key);
    if member_acc.key != &expected_member {
        return Err(PernilError::InvalidPda.into());
    }

    // Verify the vault actually holds enough balance for at least one more paid member.
    let min_expected = pot
        .quota
        .saturating_mul((pot.paid_count + pot.attended_count + 1) as u64);
    if pot.is_native_sol() {
        let rent = Rent::get()?.minimum_balance(0);
        if vault_acc.lamports().saturating_sub(rent) < pot.quota {
            return Err(PernilError::InsufficientVaultBalance.into());
        }
    } else {
        let vault_ata = next_account_info(iter)?;
        let bal = read_spl_token_amount(vault_ata, &pot.mint, vault_acc.key)?;
        if bal < pot.quota.min(min_expected) {
            return Err(PernilError::InsufficientVaultBalance.into());
        }
    }

    let seeds: &[&[u8]] = &[
        b"member",
        pot_acc.key.as_ref(),
        member_wallet.key.as_ref(),
        &[member_bump],
    ];
    ensure_pda_account(program_id, authority, member_acc, system_prog, seeds, MEMBER_SIZE)?;

    let existing = if member_acc.try_borrow_data()?[0..8] == MEMBER_MAGIC {
        Some(MemberState::unpack(&member_acc.try_borrow_data()?)?)
    } else {
        None
    };
    if let Some(m) = existing {
        if m.status != MemberStatus::Invited {
            return Err(PernilError::AlreadyPaid.into());
        }
    }

    let member = MemberState {
        bump: member_bump,
        pot: *pot_acc.key,
        wallet: *member_wallet.key,
        deposited: pot.quota,
        status: MemberStatus::Paid,
    };
    {
        let mut mdata = member_acc.try_borrow_mut_data()?;
        member.pack(&mut mdata)?;
    }
    pot.paid_count = pot.paid_count.saturating_add(1);
    save_pot(pot_acc, &pot)?;
    msg!("Pernil: external deposit recorded");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pot_roundtrip_and_pda_determinism() {
        let prog = Pubkey::new_unique();
        let auth = Pubkey::new_unique();
        let creator = Pubkey::new_unique();
        let mint = Pubkey::new_unique();
        let code = *b"TULUM7";
        let (p_addr, p_bump) = pot_pda(&prog, &code);
        let (v_addr, v_bump) = vault_pda(&prog, &p_addr);
        assert_ne!(p_addr, v_addr);

        let pot = PotState {
            bump: p_bump,
            vault_bump: v_bump,
            authority: auth,
            creator,
            mint,
            code,
            quota: 50_000_000,
            penalty_bps: 5000,
            paid_count: 3,
            attended_count: 1,
            flaked_count: 1,
            settled: false,
        };
        let mut buf = [0u8; POT_SIZE];
        pot.pack(&mut buf).unwrap();
        let unpacked = PotState::unpack(&buf).unwrap();
        assert_eq!(pot, unpacked);
        assert!(!unpacked.is_native_sol());
    }

    #[test]
    fn member_roundtrip_and_refund_math() {
        let prog = Pubkey::new_unique();
        let pot = Pubkey::new_unique();
        let wallet = Pubkey::new_unique();
        let (_, mbump) = member_pda(&prog, &pot, &wallet);
        let m = MemberState {
            bump: mbump,
            pot,
            wallet,
            deposited: 100_000_000,
            status: MemberStatus::Paid,
        };
        let mut buf = [0u8; MEMBER_SIZE];
        m.pack(&mut buf).unwrap();
        assert_eq!(MemberState::unpack(&buf).unwrap(), m);

        assert_eq!(compute_cancel_refund(100_000_000, 5000), 50_000_000);
        assert_eq!(compute_cancel_refund(100_000_000, 0), 100_000_000);
        assert_eq!(compute_cancel_refund(100_000_000, 10000), 0);
        assert_eq!(compute_cancel_refund(80_000_000, 2500), 60_000_000);
    }
}
