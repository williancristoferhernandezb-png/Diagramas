create extension if not exists pgcrypto;

-- ---------- Enums ----------
create type member_status   as enum ('invited', 'paid', 'flaked', 'attended');
create type expense_status  as enum ('pending', 'paid', 'rejected');
create type activity_type   as enum ('deposit', 'yield', 'vote', 'expense', 'penalty', 'settlement', 'info');
create type defi_protocol   as enum ('Lulo', 'Kamino');
create type expense_category as enum ('Alojamiento', 'Comida', 'Transporte', 'Actividad', 'Otro');

-- ---------- Perfiles ----------
create table profiles (
  id             uuid primary key references auth.users(id) on delete cascade,
  name           text not null default 'Anónimo',
  emoji          text not null default '🦊',
  email          text,
  auth_method    text,
  wallet         text unique,
  balance_micro  bigint not null default 0 check (balance_micro >= 0),
  face_id_pay    boolean not null default true,
  notif_deposits boolean not null default true,
  notif_votes    boolean not null default true,
  created_at     timestamptz not null default now()
);

-- ---------- Botes ----------
create table groups (
  id                 uuid primary key default gen_random_uuid(),
  code               text not null unique check (code ~ '^[A-Z0-9]{6}$'),
  name               text not null,
  emoji              text not null default '✈️',
  organizer_id       uuid not null references profiles(id),
  quota_micro        bigint not null check (quota_micro > 0),
  penalty            numeric(4,3) not null default 0.5 check (penalty between 0 and 1),
  protocol           defi_protocol not null default 'Lulo',
  apy                numeric(5,4) not null default 0.065 check (apy >= 0),
  event_date         timestamptz not null,
  check_in_open      boolean not null default false,
  escrow_address     text,
  yield_earned_micro bigint not null default 0 check (yield_earned_micro >= 0),
  settled_at         timestamptz,
  settlement         jsonb,
  created_at         timestamptz not null default now()
);

-- ---------- Miembros ----------
create table members (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid not null references groups(id) on delete cascade,
  user_id    uuid references profiles(id),
  name       text not null,
  emoji      text not null default '🦊',
  contact    text,
  status     member_status not null default 'invited',
  joined_at  timestamptz not null default now(),
  unique (group_id, user_id)
);
create index members_group_idx on members(group_id);
create index members_user_idx  on members(user_id);

-- ---------- Votaciones ----------
create table polls (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid not null references groups(id) on delete cascade,
  author_id  uuid not null references profiles(id),
  question   text not null,
  closed     boolean not null default false,
  created_at timestamptz not null default now()
);
create index polls_group_idx on polls(group_id);

create table poll_options (
  poll_id uuid not null references polls(id) on delete cascade,
  idx     int  not null check (idx >= 0),
  text    text not null,
  primary key (poll_id, idx)
);

create table poll_votes (
  poll_id    uuid not null,
  user_id    uuid not null references profiles(id),
  option_idx int  not null,
  created_at timestamptz not null default now(),
  primary key (poll_id, user_id),
  foreign key (poll_id, option_idx) references poll_options(poll_id, idx) on delete cascade
);

-- ---------- Gastos ----------
create table expenses (
  id           uuid primary key default gen_random_uuid(),
  group_id     uuid not null references groups(id) on delete cascade,
  payer_id     uuid not null references profiles(id),
  description  text not null,
  amount_micro bigint not null check (amount_micro > 0),
  category     expense_category not null default 'Otro',
  receipt_url  text,
  status       expense_status not null default 'pending',
  tx_signature text,
  created_at   timestamptz not null default now()
);
create index expenses_group_idx on expenses(group_id);

create table expense_votes (
  expense_id uuid not null references expenses(id) on delete cascade,
  user_id    uuid not null references profiles(id),
  approve    boolean not null,
  created_at timestamptz not null default now(),
  primary key (expense_id, user_id)
);

-- ---------- Actividad ----------
create table activity (
  id         uuid primary key default gen_random_uuid(),
  group_id   uuid references groups(id) on delete cascade,
  user_id    uuid references profiles(id),
  type       activity_type not null default 'info',
  text       text not null,
  created_at timestamptz not null default now()
);
create index activity_group_idx on activity(group_id, created_at desc);

-- ---------- Vista financiera (misma lógica que store.dart) ----------
create view group_financials as
with m as (
  select group_id,
         count(*) filter (where status in ('paid','attended')) as committed,
         count(*) filter (where status = 'flaked')             as flaked
  from members group by group_id
),
e as (
  select group_id, coalesce(sum(amount_micro) filter (where status = 'paid'), 0) as spent_micro
  from expenses group by group_id
)
select g.id as group_id,
       coalesce(m.committed, 0)                                    as committed,
       coalesce(m.committed, 0) * g.quota_micro                    as deposits_micro,
       (coalesce(m.flaked, 0) * g.quota_micro * g.penalty)::bigint as penalties_micro,
       coalesce(e.spent_micro, 0)                                  as spent_micro,
       g.yield_earned_micro,
       greatest(0,
         coalesce(m.committed, 0) * g.quota_micro
         + (coalesce(m.flaked, 0) * g.quota_micro * g.penalty)::bigint
         + g.yield_earned_micro
         - coalesce(e.spent_micro, 0))                             as vault_micro,
       greatest(1, coalesce(m.committed, 0) / 2 + 1)               as needed
from groups g
left join m on m.group_id = g.id
left join e on e.group_id = g.id;

-- ---------- Seguridad (RLS): clientes solo leen lo de sus botes ----------
create or replace function is_group_member(gid uuid)
returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from members where group_id = gid and user_id = auth.uid());
$$;

alter table profiles      enable row level security;
alter table groups        enable row level security;
alter table members       enable row level security;
alter table polls         enable row level security;
alter table poll_options  enable row level security;
alter table poll_votes    enable row level security;
alter table expenses      enable row level security;
alter table expense_votes enable row level security;
alter table activity      enable row level security;

create policy "perfil propio"    on profiles      for select using (id = auth.uid());
create policy "ver mis botes"    on groups        for select using (is_group_member(id));
create policy "ver miembros"     on members       for select using (is_group_member(group_id));
create policy "ver votaciones"   on polls         for select using (is_group_member(group_id));
create policy "ver opciones"     on poll_options  for select using (exists (select 1 from polls p where p.id = poll_id and is_group_member(p.group_id)));
create policy "ver votos"        on poll_votes    for select using (exists (select 1 from polls p where p.id = poll_id and is_group_member(p.group_id)));
create policy "ver gastos"       on expenses      for select using (is_group_member(group_id));
create policy "ver votos gastos" on expense_votes for select using (exists (select 1 from expenses x where x.id = expense_id and is_group_member(x.group_id)));
create policy "ver actividad"    on activity      for select using (is_group_member(group_id));

-- ---------- Realtime ----------
alter publication supabase_realtime add table members, polls, poll_votes, expenses, expense_votes, activity, groups;

-- ---------- Permisos (al final, cuando las tablas ya existen) ----------
grant usage on schema public to anon, authenticated, service_role;
grant select on all tables in schema public to authenticated;
grant all on all tables in schema public to service_role;
alter view group_financials set (security_invoker = on);
revoke all on group_financials from anon;