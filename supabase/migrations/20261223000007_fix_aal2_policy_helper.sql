-- Live fix for 42501 "permission denied for table mfa_factors"
-- Replaces existing `require_aal2_if_enrolled` RLS policies atomically via
-- ALTER POLICY (no DROP POLICY, no DELETE, zero gap in RLS protection) so they
-- call the locked-down SECURITY DEFINER helper `public.user_satisfies_aal2()`
-- instead of querying `auth.mfa_factors` directly as `authenticated`.
--
-- Safe to run on both:
--   - Live Supabase databases that ran older 20261223000004-000006 scripts
--   - Fresh local/CI databases (idempotent)
--
-- Rollback: supabase/rollbacks/20261223000007_fix_aal2_policy_helper_rollback.sql

begin;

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
declare
  rec record;
begin
  for rec in
    select tablename, cmd
    from pg_policies
    where schemaname = 'public'
      and policyname = 'require_aal2_if_enrolled'
    order by tablename
  loop
    if rec.cmd = 'SELECT' then
      execute format(
        'alter policy "require_aal2_if_enrolled" on public.%I using ((select public.user_satisfies_aal2()))',
        rec.tablename
      );
    else
      execute format(
        'alter policy "require_aal2_if_enrolled" on public.%I using ((select public.user_satisfies_aal2())) with check ((select public.user_satisfies_aal2()))',
        rec.tablename
      );
    end if;
  end loop;
end;
$$;

commit;
