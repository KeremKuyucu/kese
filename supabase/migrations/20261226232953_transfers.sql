-- Kendi hesapların arasında taşınan para: ne harcama ne gelir.
create table public.transfers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  date date not null,
  amount numeric not null check (amount > 0),
  -- Boş olan taraf, uygulamada takip edilmeyen bir hesaptır. Bilerek yabancı
  -- anahtar yok: çevrimdışı silinen bir hesap senkronu durdurmasın.
  from_account_id uuid,
  to_account_id uuid,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint transfers_between_two_accounts check (from_account_id is distinct from to_account_id)
);
alter table public.transfers enable row level security;
revoke all on public.transfers from anon;
grant select, insert, update, delete on public.transfers to authenticated;
grant all on public.transfers to service_role;

create index transfers_user_id_updated_at_idx on public.transfers (user_id, updated_at);
create policy transfers_own on public.transfers for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create trigger trg_transfers_updated_at before insert or update on public.transfers
  for each row execute function public.set_updated_at();

create or replace function public.purge_deleted_finance_records()
returns void
language plpgsql
security invoker
set search_path to ''
as $$
declare
  t text;
begin
  foreach t in array array['expenses', 'incomes', 'accounts', 'transfers', 'subscriptions', 'budgets'] loop
    execute format(
      'delete from public.%I where user_id = (select auth.uid()) and deleted_at is not null and updated_at < now() - interval ''90 days''',
      t);
  end loop;
end;
$$;
