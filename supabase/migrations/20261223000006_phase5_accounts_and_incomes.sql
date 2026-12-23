-- Phase 5A & 5B: Accounts (payment methods) & Incomes (cash flow)
-- Additive-only migration safe for live production Postgres:
--   1. Creates `public.accounts` with UNIQUE (user_id, id), owner RLS, and aal2.
--   2. Adds nullable `public.expenses.account_id` with composite FK (user_id, account_id)
--      referencing `public.accounts(user_id, id)` so cross-user references fail.
--   3. Creates `public.incomes` with amount > 0, composite FK to accounts, owner RLS,
--      and aal2.
--   4. Adds `updated_at` triggers and composite pagination indexes.
--   5. Adds `public.save_expense_with_tags_v2(..., p_account_id uuid default null)`
--      so existing 9-argument callers of `save_expense_with_tags` continue working
--      with zero overload ambiguity.
--
-- Rollback: supabase/rollbacks/20261223000006_phase5_accounts_and_incomes_rollback.sql

begin;

-- 1. Accounts / payment methods
create table if not exists public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  type text not null check (type in ('cash', 'upi', 'bank', 'card', 'wallet')),
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint uq_accounts_user_id unique (user_id, id)
);

create index if not exists idx_accounts_user_archived_name
  on public.accounts (user_id, is_archived, lower(name));

alter table public.accounts enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'accounts'
      and policyname = 'accounts_select_own'
  ) then
    create policy "accounts_select_own"
      on public.accounts for select to authenticated
      using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'accounts'
      and policyname = 'accounts_insert_own'
  ) then
    create policy "accounts_insert_own"
      on public.accounts for insert to authenticated
      with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'accounts'
      and policyname = 'accounts_update_own'
  ) then
    create policy "accounts_update_own"
      on public.accounts for update to authenticated
      using ((select auth.uid()) = user_id)
      with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'accounts'
      and policyname = 'accounts_delete_own'
  ) then
    create policy "accounts_delete_own"
      on public.accounts for delete to authenticated
      using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'accounts'
      and policyname = 'require_aal2_if_enrolled'
  ) then
    create policy "require_aal2_if_enrolled"
      on public.accounts as restrictive to authenticated
      using (
        array[(select auth.jwt()->>'aal')] <@ (
          select case
            when count(id) > 0 then array['aal2']
            else array['aal1', 'aal2']
          end
          from auth.mfa_factors
          where (select auth.uid()) = user_id and status = 'verified'
        )
      )
      with check (
        array[(select auth.jwt()->>'aal')] <@ (
          select case
            when count(id) > 0 then array['aal2']
            else array['aal1', 'aal2']
          end
          from auth.mfa_factors
          where (select auth.uid()) = user_id and status = 'verified'
        )
      );
  end if;
end;
$$;

-- 2. Nullable account_id on expenses with composite ownership FK
alter table public.expenses
  add column if not exists account_id uuid null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'fk_expenses_user_account'
      and conrelid = 'public.expenses'::regclass
  ) then
    alter table public.expenses
      add constraint fk_expenses_user_account
      foreign key (user_id, account_id)
      references public.accounts (user_id, id)
      on delete restrict;
  end if;
end;
$$;

create index if not exists idx_expenses_user_account_date
  on public.expenses (user_id, account_id, expense_date desc, id desc);

-- 3. Incomes (cash flow)
create table if not exists public.incomes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  amount numeric(14,2) not null check (amount > 0),
  source text not null check (length(trim(source)) > 0),
  account_id uuid null,
  income_date date not null,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fk_incomes_user_account
    foreign key (user_id, account_id)
    references public.accounts (user_id, id)
    on delete restrict
);

create index if not exists idx_incomes_user_date_id
  on public.incomes (user_id, income_date desc, id desc);

create index if not exists idx_incomes_user_account_date
  on public.incomes (user_id, account_id, income_date desc);

alter table public.incomes enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'incomes'
      and policyname = 'incomes_select_own'
  ) then
    create policy "incomes_select_own"
      on public.incomes for select to authenticated
      using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'incomes'
      and policyname = 'incomes_insert_own'
  ) then
    create policy "incomes_insert_own"
      on public.incomes for insert to authenticated
      with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'incomes'
      and policyname = 'incomes_update_own'
  ) then
    create policy "incomes_update_own"
      on public.incomes for update to authenticated
      using ((select auth.uid()) = user_id)
      with check ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'incomes'
      and policyname = 'incomes_delete_own'
  ) then
    create policy "incomes_delete_own"
      on public.incomes for delete to authenticated
      using ((select auth.uid()) = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'incomes'
      and policyname = 'require_aal2_if_enrolled'
  ) then
    create policy "require_aal2_if_enrolled"
      on public.incomes as restrictive to authenticated
      using (
        array[(select auth.jwt()->>'aal')] <@ (
          select case
            when count(id) > 0 then array['aal2']
            else array['aal1', 'aal2']
          end
          from auth.mfa_factors
          where (select auth.uid()) = user_id and status = 'verified'
        )
      )
      with check (
        array[(select auth.jwt()->>'aal')] <@ (
          select case
            when count(id) > 0 then array['aal2']
            else array['aal1', 'aal2']
          end
          from auth.mfa_factors
          where (select auth.uid()) = user_id and status = 'verified'
        )
      );
  end if;
end;
$$;

-- 4. Reuse public.set_updated_at() triggers on accounts and incomes
do $$
declare
  t text;
  trig text;
begin
  foreach t in array array['accounts', 'incomes']
  loop
    trig := 'trg_' || t || '_set_updated_at';
    if not exists (
      select 1 from pg_trigger
      where tgname = trig and tgrelid = ('public.' || t)::regclass
    ) then
      execute format(
        'create trigger %I before update on public.%I for each row execute function public.set_updated_at()',
        trig,
        t
      );
    end if;
  end loop;
end;
$$;

-- 5. Atomic expense + tags + account save RPC v2 (SECURITY INVOKER, keeps v1 intact)
create or replace function public.save_expense_with_tags_v2(
  p_id uuid,
  p_category_id text,
  p_amount numeric(14,2),
  p_expense_date date,
  p_note text default null,
  p_import_job_id uuid default null,
  p_tag_ids uuid[] default array[]::uuid[],
  p_expected_updated_at timestamptz default null,
  p_is_update boolean default false,
  p_account_id uuid default null
)
returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_existing public.expenses%rowtype;
  v_saved public.expenses%rowtype;
  v_old_tag_ids uuid[];
  v_new_tag_ids uuid[] := coalesce(p_tag_ids, array[]::uuid[]);
  v_tags_json jsonb;
begin
  if v_user_id is null then
    raise exception 'NOT_AUTHENTICATED' using errcode = '42501';
  end if;

  if p_account_id is not null and not exists (
    select 1 from public.accounts a
     where a.id = p_account_id and a.user_id = v_user_id
  ) then
    raise exception 'FORBIDDEN_ACCOUNT' using errcode = '42501';
  end if;

  if p_is_update then
    select * into v_existing
      from public.expenses
     where id = p_id and user_id = v_user_id
     for update;

    if not found then
      raise exception 'CONFLICT_DELETED'
        using errcode = 'P0002',
              detail = 'Expense was deleted on another device';
    end if;

    if p_expected_updated_at is not null
       and v_existing.updated_at is not null
       and v_existing.updated_at > p_expected_updated_at then
      raise exception 'CONFLICT_STALE'
        using errcode = '40001',
              detail = 'Expense was edited on another device';
    end if;

    update public.expenses
       set category_id   = p_category_id,
           amount        = p_amount,
           expense_date  = p_expense_date,
           note          = p_note,
           account_id    = p_account_id,
           import_job_id = coalesce(p_import_job_id, import_job_id)
     where id = p_id and user_id = v_user_id
     returning * into v_saved;
  else
    insert into public.expenses (
      id, user_id, category_id, amount, expense_date, note, import_job_id, account_id
    )
    values (
      p_id, v_user_id, p_category_id, p_amount, p_expense_date, p_note, p_import_job_id, p_account_id
    )
    on conflict (id) do update
      set category_id   = excluded.category_id,
          amount        = excluded.amount,
          expense_date  = excluded.expense_date,
          note          = excluded.note,
          account_id    = excluded.account_id,
          import_job_id = coalesce(excluded.import_job_id, public.expenses.import_job_id)
    where public.expenses.user_id = v_user_id
      and (
        p_expected_updated_at is null
        or public.expenses.updated_at is null
        or public.expenses.updated_at <= p_expected_updated_at
      )
    returning * into v_saved;

    if not found then
      select * into v_existing from public.expenses where id = p_id;
      if not found or v_existing.user_id <> v_user_id then
        raise exception 'FORBIDDEN' using errcode = '42501';
      end if;
      raise exception 'CONFLICT_STALE'
        using errcode = '40001',
              detail = 'Expense was edited on another device';
    end if;
  end if;

  select coalesce(array_agg(tag_id), array[]::uuid[])
    into v_old_tag_ids
    from public.expense_tags
   where expense_id = v_saved.id and user_id = v_user_id;

  delete from public.expense_tags
   where expense_id = v_saved.id and user_id = v_user_id;

  if array_length(v_new_tag_ids, 1) > 0 then
    insert into public.expense_tags (user_id, expense_id, tag_id)
    select v_user_id, v_saved.id, t.id
      from public.tags t
     where t.user_id = v_user_id and t.id = any(v_new_tag_ids)
    on conflict (expense_id, tag_id) do nothing;
  end if;

  if array_length(v_old_tag_ids, 1) > 0 then
    delete from public.tags t
     where t.user_id = v_user_id
       and t.id = any(v_old_tag_ids)
       and not (t.id = any(v_new_tag_ids))
       and not exists (
         select 1 from public.expense_tags et
          where et.tag_id = t.id and et.user_id = v_user_id
       );
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', t.id,
        'user_id', t.user_id,
        'name', t.name,
        'color', t.color
      ) order by t.name
    ),
    '[]'::jsonb
  )
    into v_tags_json
    from public.expense_tags et
    join public.tags t
      on t.id = et.tag_id and t.user_id = v_user_id
   where et.expense_id = v_saved.id and et.user_id = v_user_id;

  return to_jsonb(v_saved) || jsonb_build_object('tags', v_tags_json);
end;
$$;

revoke all on function public.save_expense_with_tags_v2(
  uuid, text, numeric, date, text, uuid, uuid[], timestamptz, boolean, uuid
) from public;

grant execute on function public.save_expense_with_tags_v2(
  uuid, text, numeric, date, text, uuid, uuid[], timestamptz, boolean, uuid
) to authenticated;

commit;
