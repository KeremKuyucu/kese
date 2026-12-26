-- Her ay tekrarlanan gelirler: ayın kaçında ekleneceği (boşsa tekrarlanmaz).
-- Serinin yalnızca en yeni kaydı bu değeri taşır; sonraki ayı uygulama ekler.
alter table public.incomes
  add column repeat_day smallint check (repeat_day between 1 and 31);
