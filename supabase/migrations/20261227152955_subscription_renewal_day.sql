-- Ayın 29-31'inde yenilenen abonelikler: yenileme kısa bir aya denk gelip öne
-- çekildiğinde asıl gün burada tutulur (31 Ocak -> 28 Şubat -> 31 Mart).
alter table public.subscriptions
  add column renewal_day smallint check (renewal_day between 1 and 31);
