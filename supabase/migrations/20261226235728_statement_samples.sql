-- Listede olmayan bankalar için kullanıcıların gönderdiği, telefonda
-- sansürlenmiş ekstre düzenleri. Uygulama yalnızca ekler, kimse okuyamaz.
create table public.statement_samples (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  bank_name text not null check (char_length(btrim(bank_name)) between 1 and 60),
  file_type text not null check (file_type in ('pdf', 'xls', 'xlsx')),
  content jsonb not null check (jsonb_typeof(content) = 'array' and octet_length(content::text) <= 300000),
  created_at timestamptz not null default now()
);
alter table public.statement_samples enable row level security;
revoke all on public.statement_samples from anon, authenticated;
grant insert (bank_name, file_type, content) on public.statement_samples to authenticated;
grant all on public.statement_samples to service_role;

create index statement_samples_user_id_created_at_idx on public.statement_samples (user_id, created_at);
create policy statement_samples_insert_own on public.statement_samples for insert to authenticated
  with check ((select auth.uid()) = user_id);

-- Kullanıcı başına günde en fazla 5 örnek.
create function public.limit_statement_samples() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if (select count(*) from public.statement_samples
      where user_id = new.user_id and created_at > now() - interval '1 day') >= 5 then
    raise exception 'sample_limit' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
revoke execute on function public.limit_statement_samples() from public, anon, authenticated;
create trigger trg_statement_samples_limit before insert on public.statement_samples
  for each row execute function public.limit_statement_samples();
