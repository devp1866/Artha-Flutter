-- People you lend to / borrow from
create table ledger_people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  name text not null,
  created_at timestamptz default now(),
  unique (user_id, name)
);
alter table ledger_people enable row level security;
create policy "Users manage own ledger_people" on ledger_people
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Individual lend/borrow/repayment entries
create table ledger_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  person_id uuid references ledger_people not null,
  direction text not null check (direction in ('gave','received')), -- 'gave' = they owe you, 'received' = you owe them
  amount numeric(12,2) not null check (amount > 0),
  entry_date date not null,
  note text,
  is_settled boolean default false,
  created_at timestamptz default now()
);
alter table ledger_entries enable row level security;
create policy "Users manage own ledger_entries" on ledger_entries
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);