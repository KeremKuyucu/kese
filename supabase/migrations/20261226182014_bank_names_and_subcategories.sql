-- İşyeri hafızası: ekstrede bankanın yazdığı ad saklanır, description ise
-- uygulamada gösterilen (kullanıcının değiştirebildiği) addır.
alter table public.expenses
  add column bank_description text,
  -- Ana kategorinin içindeki isteğe bağlı grup. Boş: uygulama addan bulur.
  add column subcategory text;
alter table public.incomes
  add column bank_description text;
