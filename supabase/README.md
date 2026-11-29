# Supabase

Projektet saknar ännu en komplett schemadump. Filerna här är de ändringar som gjorts sedan 2026-11-29.

## Ordning första gången

1. **Backup först:** `bash scripts/backup-db.sh` (frågar efter databaslösenordet, sparar i `~/Backups/Oxidize/`, utanför repot). Kräver `brew install libpq`.
2. Kör `migrations/20261129000001_rls_hardening.sql` i SQL Editor.
3. Kör `migrations/20261129000002_sessions_rpe.sql` i SQL Editor.
4. Kontrollera: `select tablename, rowsecurity from pg_tables where schemaname = 'public';` – alla ska vara `true`.

## Edge Function `generate-routine`

```
supabase login
supabase link --project-ref <ref>
supabase secrets set ANTHROPIC_API_KEY=<nyckel>
supabase functions deploy generate-routine
```

Valfritt: `supabase secrets set CLAUDE_MODEL=<modell-id>` (standard `claude-opus-5-5`).
Funktionen kräver inloggad användare (JWT verifieras av Supabase).
