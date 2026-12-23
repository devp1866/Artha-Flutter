-- Rollback for 20261223000003_ai_rate_limit.sql
-- Drops the RPC function added in Phase 3. Keeps `public.ai_usage_daily` intact
-- (DROP TABLE is forbidden on live data; table is harmless without callers).

begin;

drop function if exists public.consume_ai_quota(uuid, integer);

commit;
