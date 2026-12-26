-- Hesaplar: ekstrenin ya da kullanıcının söylediği son bakiye saklanır.
-- Sonradan elle eklenen kayıtlar uygulamada bunun üstüne sayılır.
create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) > 0),
  kind text not null check (kind in ('bank', 'savings', 'investment')),
  bank text,
  -- IBAN'ın tamamı bilerek saklanmaz.
  iban_last4 text check (iban_last4 ~ '^[0-9]{4}$'),
  balance numeric not null,
  balance_date date not null,
  balance_set_at timestamptz not null,
  is_from_statement boolean not null default false,
  counted_day_moves numeric,
  created_at timestamptz not null default now()
);
alter table public.accounts enable row level security;
revoke all on public.accounts from anon;
grant select, insert, update, delete on public.accounts to authenticated;
grant all on public.accounts to service_role;

create index accounts_user_id_idx on public.accounts (user_id);
create policy accounts_own on public.accounts for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Bilerek yabancı anahtar yok: çevrimdışı silinen bir hesap senkronu durdurmasın.
alter table public.expenses add column account_id uuid;
alter table public.incomes add column account_id uuid;
