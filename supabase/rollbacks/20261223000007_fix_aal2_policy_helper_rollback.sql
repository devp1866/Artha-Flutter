-- Rollback for 20261223000007_fix_aal2_policy_helper.sql
-- WARNING: Restoring the previous policy expression re-introduces
-- `42501: permission denied for table mfa_factors` for `authenticated` users
-- because `authenticated` does not have SELECT privilege on `auth.mfa_factors`.
-- Only use this if you specifically intend to revert to the pre-patch state.
-- To safely turn off aal2 enforcement instead, use the 000004/000005 rollbacks.

begin;

do $$
declare
  rec record;
  old_expr text := $expr$
    array[(select auth.jwt()->>'aal')] <@ (
      select case
        when count(id) > 0 then array['aal2']
        else array['aal1', 'aal2']
      end
      from auth.mfa_factors
      where (select auth.uid()) = user_id
        and status = 'verified'
    )
  $expr$;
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
        'alter policy "require_aal2_if_enrolled" on public.%I using (%s)',
        rec.tablename,
        old_expr
      );
    else
      execute format(
        'alter policy "require_aal2_if_enrolled" on public.%I using (%s) with check (%s)',
        rec.tablename,
        old_expr,
        old_expr
      );
    end if;
  end loop;
end;
$$;

commit;
