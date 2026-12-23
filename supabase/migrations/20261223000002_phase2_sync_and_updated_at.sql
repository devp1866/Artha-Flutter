-- Phase 2: Data correctness and sync
-- Additive-only migration safe for live production Postgres:
--   1. Adds nullable `updated_at timestamptz default now()` to editable user tables.
--   2. Adds `public.set_updated_at()` trigger function and BEFORE UPDATE triggers.
--   3. Adds `SECURITY INVOKER` RPC `public.save_expense_with_tags(...)` for atomic,
--      conflict-checked expense + tag saves under caller RLS.
--
-- Forbidden ops avoided: no DROP TABLE, DROP COLUMN, TRUNCATE, DELETE,
-- column type changes, or renames. Existing `delete_user()` stays untouched
-- for older released app versions during changeover.
--
-- Rollback: supabase/rollbacks/20261223000002_phase2_sync_and_updated_at_rollback.sql

begin;

-- 1. Add updated_at to all editable user tables
alter table public.expenses           add column if not exists updated_at timestamptz default now();
alter table public.ledger_entries     add column if not exists updated_at timestamptz default now();
alter table public.ledger_people      add column if not exists updated_at timestamptz default now();
alter table public.categories         add column if not exists updated_at timestamptz default now();
alter table public.tags               add column if not exists updated_at timestamptz default now();
alter table public.budgets            add column if not exists updated_at timestamptz default now();
alter table public.recurring_expenses add column if not exists updated_at timestamptz default now();
alter table public.subscriptions      add column if not exists updated_at timestamptz default now();
alter table public.profiles           add column if not exists updated_at timestamptz default now();

-- 2. Shared trigger function to bump updated_at on every UPDATE
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

do $$
declare
  t text;
  trig text;
begin
  foreach t in array array[
    'expenses',
    'ledger_entries',
    'ledger_people',
    'categories',
    'tags',
    'budgets',
    'recurring_expenses',
    'subscriptions',
    'profiles'
  ]
  loop
    trig := 'trg_' || t || '_set_updated_at';
    if not exists (
      select 1
      from pg_trigger
      where tgname = trig
        and tgrelid = ('public.' || t)::regclass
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

-- 3. Helpful composite indexes for stable paginated reads (date/created_at, id)
create index if not exists idx_expenses_user_date_id
  on public.expenses (user_id, expense_date desc, id desc);

create index if not exists idx_ledger_entries_user_date_id
  on public.ledger_entries (user_id, entry_date desc, id desc);

-- 4. Atomic expense + tags save RPC (SECURITY INVOKER — full RLS enforced)
-- Error codes returned to client:
--   P0002 / 'CONFLICT_DELETED' : row no longer exists on server (delete vs edit)
--   40001 / 'CONFLICT_STALE'   : server row has newer updated_at (edit vs edit)
--   42501 / 'FORBIDDEN'        : row is not owned by auth.uid()
create or replace function public.save_expense_with_tags(
  p_id uuid,
  p_category_id text,
  p_amount numeric(14,2),
  p_expense_date date,
  p_note text default null,
  p_import_job_id uuid default null,
  p_tag_ids uuid[] default array[]::uuid[],
  p_expected_updated_at timestamptz default null,
  p_is_update boolean default false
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

  if p_is_update then
    select *
      into v_existing
      from public.expenses
     where id = p_id
       and user_id = v_user_id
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
           import_job_id = coalesce(p_import_job_id, import_job_id)
     where id = p_id
       and user_id = v_user_id
     returning * into v_saved;
  else
    insert into public.expenses (
      id, user_id, category_id, amount, expense_date, note, import_job_id
    )
    values (
      p_id, v_user_id, p_category_id, p_amount, p_expense_date, p_note, p_import_job_id
    )
    on conflict (id) do update
      set category_id   = excluded.category_id,
          amount        = excluded.amount,
          expense_date  = excluded.expense_date,
          note          = excluded.note,
          import_job_id = coalesce(excluded.import_job_id, public.expenses.import_job_id)
    where public.expenses.user_id = v_user_id
      and (
        p_expected_updated_at is null
        or public.expenses.updated_at is null
        or public.expenses.updated_at <= p_expected_updated_at
      )
    returning * into v_saved;

    if not found then
      select *
        into v_existing
        from public.expenses
       where id = p_id;

      if not found then
        raise exception 'FORBIDDEN' using errcode = '42501';
      end if;

      if v_existing.user_id <> v_user_id then
        raise exception 'FORBIDDEN' using errcode = '42501';
      end if;

      raise exception 'CONFLICT_STALE'
        using errcode = '40001',
              detail = 'Expense was edited on another device';
    end if;
  end if;

  -- Replace tags atomically inside the same transaction (no UPDATE policy needed)
  select coalesce(array_agg(tag_id), array[]::uuid[])
    into v_old_tag_ids
    from public.expense_tags
   where expense_id = v_saved.id
     and user_id = v_user_id;

  delete from public.expense_tags
   where expense_id = v_saved.id
     and user_id = v_user_id;

  if array_length(v_new_tag_ids, 1) > 0 then
    insert into public.expense_tags (user_id, expense_id, tag_id)
    select v_user_id, v_saved.id, t.id
      from public.tags t
     where t.user_id = v_user_id
       and t.id = any(v_new_tag_ids)
    on conflict (expense_id, tag_id) do nothing;
  end if;

  -- Clean up any tags removed from this expense that are no longer referenced
  if array_length(v_old_tag_ids, 1) > 0 then
    delete from public.tags t
     where t.user_id = v_user_id
       and t.id = any(v_old_tag_ids)
       and not (t.id = any(v_new_tag_ids))
       and not exists (
         select 1
           from public.expense_tags et
          where et.tag_id = t.id
            and et.user_id = v_user_id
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
      on t.id = et.tag_id
     and t.user_id = v_user_id
   where et.expense_id = v_saved.id
     and et.user_id = v_user_id;

  return to_jsonb(v_saved) || jsonb_build_object('tags', v_tags_json);
end;
$$;

revoke all on function public.save_expense_with_tags(
  uuid, text, numeric, date, text, uuid, uuid[], timestamptz, boolean
) from public;

grant execute on function public.save_expense_with_tags(
  uuid, text, numeric, date, text, uuid, uuid[], timestamptz, boolean
) to authenticated;

commit;
