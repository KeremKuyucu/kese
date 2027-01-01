-- Uygulama tablolarda yalnızca okur, ekler, değiştirir ve siler. Supabase'in
-- varsayılan olarak verdiği diğer yetkiler (TRUNCATE, REFERENCES, TRIGGER,
-- MAINTAIN) kaldırılır. Kayıtlar ve RLS kuralları değişmez.
revoke all on public.expenses, public.subscriptions, public.budgets,
  public.incomes, public.accounts, public.transfers, public.fund_lots,
  public.cpi_indices, public.admin_users from authenticated;
grant select, insert, update, delete on public.expenses, public.subscriptions,
  public.budgets, public.incomes, public.accounts, public.transfers,
  public.fund_lots, public.cpi_indices to authenticated;
grant select on public.admin_users to authenticated;
