-- Phase 3 (Step 1 of 2): Enforce MFA (aal2) on ONE table first (`public.expenses`)
-- Apply ONLY after taking a fresh CSV export.
-- Test sign-in & expenses screen with BOTH:
--   (a) a test account WITHOUT 2FA enabled (must keep working normally at aal1)
--   (b) a test account WITH verified 2FA enabled (must be blocked at aal1, work at aal2)
-- Only after BOTH pass should you run 20261223000005_aal2_step2_remaining_tables.sql.
--
-- Rollback: supabase/rollbacks/20261223000004_aal2_step1_expenses_rollback.sql

begin;

-- Helper function with SECURITY DEFINER so RLS policies never require granting
-- SELECT on auth.mfa_factors to the authenticated role.
create or replace function public.user_satisfies_aal2()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and (
      coalesce((select auth.jwt()->>'aal'), '') = 'aal2'
      or not exists (
        select 1
        from auth.mfa_factors
        where user_id = (select auth.uid())
          and status = 'verified'
      )
    );
$$;

revoke all on function public.user_satisfies_aal2() from public, anon;
grant execute on function public.user_satisfies_aal2() to authenticated;

do $$
begin
  if not exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and tablename = 'expenses'
      and policyname = 'require_aal2_if_enrolled'
  ) then
    create policy "require_aal2_if_enrolled"
      on public.expenses
      as restrictive
      to authenticated
      using ((select public.user_satisfies_aal2()))
      with check ((select public.user_satisfies_aal2()));
  end if;
end;
$$;

commit;
