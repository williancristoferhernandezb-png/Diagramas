-- Planes (un viaje, una cena, una fiesta)
create table plans (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  deposit_usdc numeric not null,
  created_at timestamptz default now()
);

-- Miembros de cada plan
create table members (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid references plans(id),
  name text not null,
  wallet text,
  status text default 'joined', -- joined, checked, flaked
  created_at timestamptz default now()
);

-- Votaciones
create table polls (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid references plans(id),
  title text not null
);

create table poll_options (
  id uuid primary key default gen_random_uuid(),
  poll_id uuid references polls(id),
  label text not null,
  votes int default 0
);

-- Gastos
create table expenses (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid references plans(id),
  title text not null,
  amount_usdc numeric not null,
  payer text not null,
  approvals int default 1,
  paid boolean default false
);