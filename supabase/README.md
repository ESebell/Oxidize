# Supabase

Projektet saknar ännu en komplett schemadump. Filerna här är de ändringar som gjorts sedan 2026-11-29.

## Ordning första gången

1. **Backup först** (kräver databaslösenordet, Settings → Database):
   `supabase db dump --db-url "postgresql://postgres:<LÖSENORD>@db.<ref>.supabase.co:5432/postgres" -f backup.sql`
   och samma kommando med `--data-only -f backup-data.sql`. Lägg inte filerna i repot.
2. Kör `migrations/20261129000001_rls_hardening.sql` i SQL Editor.
3. Kör `migrations/20261129000002_sessions_rpe.sql` i SQL Editor.
4. Kontrollera: `select tablename, rowsecurity from pg_tables where schemaname = 'public';` – alla ska vara `true`.
5. Lägg schemadumpen (utan data) som baslinje: `supabase db dump --db-url ... -f migrations/20261129000000_baseline.sql`.

## Edge Function `generate-routine`

```
supabase login
supabase link --project-ref <ref>
supabase secrets set ANTHROPIC_API_KEY=<nyckel>
supabase functions deploy generate-routine
```

Valfritt: `supabase secrets set CLAUDE_MODEL=<modell-id>` (standard `claude-opus-5-5`).
Funktionen kräver inloggad användare (JWT verifieras av Supabase).
