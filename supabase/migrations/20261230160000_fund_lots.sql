-- Fon ve altın fonu alışları. Her alış ayrı satırdır; güncel değer uygulamada
-- adet × son fiyat olarak hesaplanır. Mevcut tablolar ve kayıtlar değişmez.
create table public.fund_lots (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  -- Bilerek yabancı anahtar yok: çevrimdışı silinen bir hesap senkronu durdurmasın.
  account_id uuid not null,
  kind text not null check (kind in ('fund', 'gold')),
  fund_code text not null check (fund_code ~ '^[A-Z0-9]{2,10}$'),
  units numeric not null check (units > 0),
  -- Tüm adetler için ödenen TL.
  cost numeric not null check (cost > 0),
  bought_on date not null,
  -- Tutar hesabın TL bakiyesinin içindeyse uygulama onu TL olarak saymaz.
  paid_from_balance boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
alter table public.fund_lots enable row level security;
revoke all on public.fund_lots from anon;
grant select, insert, update, delete on public.fund_lots to authenticated;
grant all on public.fund_lots to service_role;

create index fund_lots_user_id_updated_at_idx on public.fund_lots (user_id, updated_at);
create policy fund_lots_own on public.fund_lots for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create trigger trg_fund_lots_updated_at before insert or update on public.fund_lots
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
  foreach t in array array['expenses', 'incomes', 'accounts', 'transfers', 'fund_lots', 'subscriptions', 'budgets'] loop
    execute format(
      'delete from public.%I where user_id = (select auth.uid()) and deleted_at is not null and updated_at < now() - interval ''90 days''',
      t);
  end loop;
end;
$$;
