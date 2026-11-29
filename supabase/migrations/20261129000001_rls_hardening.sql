-- Stänger anonym läsning av sessions, last_weights och app_config.
-- Idempotent: kan köras flera gånger. Kör i Supabase SQL Editor.
--
-- Före 2026-11-29 gick sessions och last_weights att läsa utan inloggning,
-- och app_config (gemini_api_key) likaså.

do $$
declare
  t text;
  p record;
begin
  foreach t in array array['sessions', 'last_weights'] loop
    -- Ta bort alla befintliga policyer (okända namn, minst en var för tillåtande).
    for p in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', p.policyname, t);
    end loop;

    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I force row level security', t);

    -- lower(...::text) fungerar oavsett om user_id är uuid eller text.
    execute format($f$
      create policy "owner_all" on public.%I
        for all to authenticated
        using (lower(user_id::text) = (select auth.uid())::text)
        with check (lower(user_id::text) = (select auth.uid())::text)
    $f$, t);

    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- app_config: ingen klient ska kunna läsa den. Edge Function använder en secret i stället.
do $$
declare p record;
begin
  for p in select policyname from pg_policies where schemaname = 'public' and tablename = 'app_config' loop
    execute format('drop policy %I on public.app_config', p.policyname);
  end loop;
end $$;
alter table public.app_config enable row level security;
revoke all on public.app_config from anon, authenticated;
delete from public.app_config where config_key = 'gemini_api_key';
