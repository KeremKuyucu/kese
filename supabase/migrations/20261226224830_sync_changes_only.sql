-- Uygulama yalnızca değişenleri indirebilsin diye her kayıtta sunucunun yazdığı
-- değişiklik tarihi ve silinme işareti tutulur.
alter table public.expenses
  add column updated_at timestamptz not null default now(),
  add column deleted_at timestamptz;
alter table public.incomes
  add column updated_at timestamptz not null default now(),
  add column deleted_at timestamptz;
alter table public.accounts
  add column updated_at timestamptz not null default now(),
  add column deleted_at timestamptz;
alter table public.subscriptions add column deleted_at timestamptz;

-- Tarihi her zaman sunucu yazar: telefonun saati yanlışsa değişiklik kaçmasın.
drop trigger trg_subscriptions_updated_at on public.subscriptions;
drop trigger trg_budgets_set_updated_at on public.budgets;
do $$
declare
  t text;
begin
  foreach t in array array['expenses', 'incomes', 'accounts', 'subscriptions', 'budgets'] loop
    execute format(
      'create trigger %I before insert or update on public.%I for each row execute function public.set_updated_at()',
      'trg_' || t || '_updated_at', t);
    execute format(
      'create index %I on public.%I (user_id, updated_at)',
      t || '_user_id_updated_at_idx', t);
  end loop;
end;
$$;

-- Silinmiş kayıtları 90 gün sonra tamamen kaldırır. Uygulama tam eşitlemede
-- çağırır; 80 günden uzun kapalı kalan cihaz zaten her şeyi baştan karşılaştırır.
create function public.purge_deleted_finance_records()
returns void
language plpgsql
security invoker
set search_path to ''
as $$
declare
  t text;
begin
  foreach t in array array['expenses', 'incomes', 'accounts', 'subscriptions', 'budgets'] loop
    execute format(
      'delete from public.%I where user_id = (select auth.uid()) and deleted_at is not null and updated_at < now() - interval ''90 days''',
      t);
  end loop;
end;
$$;
revoke execute on function public.purge_deleted_finance_records() from public, anon;
grant execute on function public.purge_deleted_finance_records() to authenticated;
