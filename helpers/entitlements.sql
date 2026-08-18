-- One row per user, defaults everyone to fully unlocked
create table if not exists public.user_entitlements (
  user_id uuid primary key references auth.users,
  tier text not null default 'free' check (tier in ('free','grandfathered','premium')),
  is_early_adopter boolean not null default true,
  granted_at timestamptz default now()
);

alter table public.user_entitlements enable row level security;
create policy "Users read own entitlement" on public.user_entitlements
  for select using (auth.uid() = user_id);
-- Deliberately no insert/update/delete policy for regular users — only a
-- service-role Edge Function should ever change tier, once billing exists.

-- Single global switch, one row only, controls whether gating logic is even active
create table if not exists public.app_config (
  id boolean primary key default true check (id),
  monetization_enabled boolean not null default false,
  grandfather_cutoff timestamptz
);

-- Insert default row if not exists
insert into public.app_config (id, monetization_enabled)
values (true, false)
on conflict (id) do nothing;

alter table public.app_config enable row level security;
create policy "Anyone can read app_config" on public.app_config
  for select using (true);

-- Function to handle new user sign-up
create or replace function public.on_auth_user_created_entitlements()
returns trigger as $$
begin
  insert into public.user_entitlements (user_id, tier, is_early_adopter)
  values (new.id, 'free', true);
  return new;
end;
$$ language plpgsql security definer;

-- Trigger for auth.users
drop trigger if exists on_auth_user_created_entitlements on auth.users;
create trigger on_auth_user_created_entitlements
  after insert on auth.users
  for each row execute procedure public.on_auth_user_created_entitlements();

-- Backfill for any existing users
insert into public.user_entitlements (user_id, tier, is_early_adopter)
select id, 'free', true from auth.users
where id not in (select user_id from public.user_entitlements);
