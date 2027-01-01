-- Kese: sonraki migration'ların üzerine kurulduğu ilk tablolar.
--
-- Yalnızca yeni bir Supabase projesi içindir. Bu tablolar zaten varsa ilk
-- "create table" hata verir ve hiçbir şey değişmez.
--
-- Bu hâliyle kayıtlara yalnızca admin erişir; sonraki migration'lar kayıtları
-- kullanıcıya göre ayırır ve buradaki admin kurallarını kaldırır.

-- 1) Tablolar ----------------------------------------------------------------

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  date date not null,
  description text not null,
  amount numeric(12,2) not null,
  currency varchar(3) default 'TRY',
  category text not null,
  installment text,
  created_at timestamptz default now()
);

create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null default 'other',
  price numeric(10,2) not null default 0.00,
  currency text not null default 'TRY',
  billing_cycle text not null default 'monthly',
  renewal_date date not null,
  status text not null default 'active',
  payment_method text,
  auto_renew boolean not null default true,
  url text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.budgets (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  budget_type text not null default 'expense',
  amount_limit numeric(14,2) not null,
  currency text not null default 'TRY',
  period_type text not null default 'monthly',
  start_date date not null,
  end_date date,
  category_filter_mode text not null default 'all',
  categories text[] not null default '{}',
  color_hex text not null default '#4FC3F7',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint budgets_name_not_empty check (char_length(btrim(name)) > 0),
  constraint budgets_type_check check (budget_type in ('expense', 'savings')),
  constraint budgets_amount_limit_positive check (amount_limit > 0),
  constraint budgets_currency_check check (currency ~ '^[A-Z]{3}$'),
  constraint budgets_period_type_check
    check (period_type in ('weekly', 'monthly', 'yearly', 'custom')),
  constraint budgets_date_range_check check (
    (period_type = 'custom' and end_date is not null and end_date >= start_date)
    or (period_type <> 'custom' and (end_date is null or end_date >= start_date))
  ),
  constraint budgets_category_mode_check
    check (category_filter_mode in ('all', 'include', 'exclude')),
  constraint budgets_categories_consistency_check check (
    (category_filter_mode = 'all' and cardinality(categories) = 0)
    or (category_filter_mode in ('include', 'exclude') and cardinality(categories) > 0)
  ),
  constraint budgets_color_hex_check check (color_hex ~ '^#[0-9A-Fa-f]{6}$')
);

-- Aylık TÜFE endeksi; period 'YYYY-AA' biçimindedir. Değerler seed.sql içinde.
create table public.cpi_indices (
  period varchar(7) primary key,
  index_value numeric(8,2) not null
);

-- TÜFE tablosuna uygulama üzerinden yazabilen hesaplar. Boş kalabilir.
create table public.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  role text not null default 'super_admin',
  created_at timestamptz default now()
);

create index idx_subscriptions_renewal_date on public.subscriptions (renewal_date);
create index idx_subscriptions_status on public.subscriptions (status);
create index idx_budgets_updated_at on public.budgets (updated_at);

-- 2) Fonksiyonlar ve tetikleyiciler --------------------------------------------

create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select case
    when (select auth.uid()) is null then false
    else exists (
      select 1 from public.admin_users as au
      where au.user_id = (select auth.uid())
    )
  end;
$$;
revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated, service_role;

create function public.set_updated_at()
returns trigger
language plpgsql
set search_path to ''
as $$
begin
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;
revoke execute on function public.set_updated_at() from public, anon;
grant execute on function public.set_updated_at() to authenticated, service_role;

create trigger trg_subscriptions_updated_at before update on public.subscriptions
  for each row execute function public.set_updated_at();
create trigger trg_budgets_set_updated_at before update on public.budgets
  for each row execute function public.set_updated_at();

-- 3) Yetkiler ve RLS -----------------------------------------------------------

alter table public.expenses enable row level security;
alter table public.subscriptions enable row level security;
alter table public.budgets enable row level security;
alter table public.cpi_indices enable row level security;
alter table public.admin_users enable row level security;

revoke all on public.expenses, public.subscriptions, public.budgets,
  public.cpi_indices, public.admin_users from anon, authenticated;
grant select, insert, update, delete on public.expenses, public.subscriptions,
  public.budgets, public.cpi_indices to authenticated;
grant select on public.admin_users to authenticated;
grant all on public.expenses, public.subscriptions, public.budgets,
  public.cpi_indices, public.admin_users to service_role;

do $$
declare
  t text;
begin
  foreach t in array array['expenses', 'subscriptions', 'budgets', 'cpi_indices'] loop
    execute format(
      'create policy %I on public.%I for select to authenticated using ((select public.is_admin()))',
      t || '_admin_select', t);
    execute format(
      'create policy %I on public.%I for insert to authenticated with check ((select public.is_admin()))',
      t || '_admin_insert', t);
    execute format(
      'create policy %I on public.%I for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()))',
      t || '_admin_update', t);
    execute format(
      'create policy %I on public.%I for delete to authenticated using ((select public.is_admin()))',
      t || '_admin_delete', t);
  end loop;
end;
$$;

create policy admin_users_select_own on public.admin_users for select to authenticated
  using ((select auth.uid()) = user_id);
