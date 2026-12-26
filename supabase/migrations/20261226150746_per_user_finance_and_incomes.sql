-- Kese: kayıtları kullanıcıya göre ayırır, gelir tablosunu ve
-- harcama <-> abonelik eşleşmesini ekler.
--
-- Geriye uyumluluk:
--  * Eski uygulama sürümleri user_id göndermez; varsayılan auth.uid() doldurur.
--  * kuyucu.dev paneli service_role ile yazar (auth.uid() boştur); bu durumda
--    tetikleyici kaydı ilk admin hesabına bağlar.

-- 1) Sahiplik ---------------------------------------------------------------

create or replace function public.set_finance_owner()
returns trigger
language plpgsql
set search_path to ''
as $$
begin
  if new.user_id is null then
    new.user_id := coalesce(
      (select auth.uid()),
      (select au.user_id from public.admin_users au order by au.created_at limit 1)
    );
  end if;
  return new;
end;
$$;

revoke execute on function public.set_finance_owner() from public, anon, authenticated;

alter table public.expenses
  add column user_id uuid references auth.users (id) on delete cascade;
alter table public.subscriptions
  add column user_id uuid references auth.users (id) on delete cascade;
alter table public.budgets
  add column user_id uuid references auth.users (id) on delete cascade;

update public.expenses
  set user_id = (select user_id from public.admin_users order by created_at limit 1);
update public.subscriptions
  set user_id = (select user_id from public.admin_users order by created_at limit 1);
update public.budgets
  set user_id = (select user_id from public.admin_users order by created_at limit 1);

alter table public.expenses
  alter column user_id set default auth.uid(), alter column user_id set not null;
alter table public.subscriptions
  alter column user_id set default auth.uid(), alter column user_id set not null;
alter table public.budgets
  alter column user_id set default auth.uid(), alter column user_id set not null;

-- 2) Harcama <-> abonelik eşleşmesi ------------------------------------------
-- Bilerek yabancı anahtar yok: uygulama çevrimdışı çalışır ve silinmiş bir
-- aboneliğe bağlı harcama gönderebilir; bu, senkronu durdurmamalı.

alter table public.expenses add column subscription_id uuid;

-- 3) Gelirler ---------------------------------------------------------------

create table public.incomes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  date date not null,
  description text not null check (char_length(btrim(description)) > 0),
  amount numeric not null check (amount > 0),
  currency text not null default 'TRY' check (currency ~ '^[A-Z]{3}$'),
  category text not null,
  created_at timestamptz not null default now()
);
alter table public.incomes enable row level security;
revoke all on public.incomes from anon;
grant select, insert, update, delete on public.incomes to authenticated;
grant all on public.incomes to service_role;

-- 4) Tetikleyiciler ve indeksler ----------------------------------------------

create trigger trg_expenses_owner before insert on public.expenses
  for each row execute function public.set_finance_owner();
create trigger trg_subscriptions_owner before insert on public.subscriptions
  for each row execute function public.set_finance_owner();
create trigger trg_budgets_owner before insert on public.budgets
  for each row execute function public.set_finance_owner();
create trigger trg_incomes_owner before insert on public.incomes
  for each row execute function public.set_finance_owner();

create index expenses_user_id_date_idx on public.expenses (user_id, date desc);
create index subscriptions_user_id_idx on public.subscriptions (user_id);
create index budgets_user_id_idx on public.budgets (user_id);
create index incomes_user_id_date_idx on public.incomes (user_id, date desc);

-- 5) RLS: herkes yalnızca kendi kayıtlarını görür ve değiştirir ---------------

drop policy expenses_admin_select on public.expenses;
drop policy expenses_admin_insert on public.expenses;
drop policy expenses_admin_update on public.expenses;
drop policy expenses_admin_delete on public.expenses;
drop policy subscriptions_admin_select on public.subscriptions;
drop policy subscriptions_admin_insert on public.subscriptions;
drop policy subscriptions_admin_update on public.subscriptions;
drop policy subscriptions_admin_delete on public.subscriptions;
drop policy budgets_admin_select on public.budgets;
drop policy budgets_admin_insert on public.budgets;
drop policy budgets_admin_update on public.budgets;
drop policy budgets_admin_delete on public.budgets;

create policy expenses_own on public.expenses for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy subscriptions_own on public.subscriptions for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy budgets_own on public.budgets for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy incomes_own on public.incomes for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- TÜFE herkese açık bir istatistik: oturum açan herkes okur, yalnızca admin yazar.
drop policy cpi_indices_admin_select on public.cpi_indices;
create policy cpi_indices_read on public.cpi_indices for select to authenticated
  using (true);
