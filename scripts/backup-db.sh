#!/bin/bash
# Säkerhetskopierar Oxidize-databasen till ~/Backups/Oxidize (utanför det publika repot).
# Lösenordet skrivs in dolt och sparas ingenstans.
set -euo pipefail

REF="ytnwppbepeojvyedrbnb"
PG_DUMP="/opt/homebrew/opt/libpq/bin/pg_dump"
OUT="$HOME/Backups/Oxidize/$(date +%Y-%m-%d_%H%M)"

read -r -s -p "Databaslösenord (syns inte när du skriver): " PGPASSWORD
echo
export PGPASSWORD
mkdir -p "$OUT"

ok=""
for host in aws-0-eu-north-1 aws-1-eu-north-1; do
  conn="host=$host.pooler.supabase.com port=5432 dbname=postgres user=postgres.$REF sslmode=require"
  if "$PG_DUMP" "$conn" --schema=public --no-owner -f "$OUT/public.sql" 2>"$OUT/error.log"; then
    "$PG_DUMP" "$conn" --data-only -t auth.users -t auth.identities -f "$OUT/auth-users.sql" 2>>"$OUT/error.log" || true
    ok="yes"
    break
  fi
done
unset PGPASSWORD

if [ -z "$ok" ]; then
  echo "Backupen misslyckades:"
  tail -3 "$OUT/error.log"
  exit 1
fi

chmod -R go-rwx "$OUT"
echo "Klart. Sparat i $OUT"
for t in sessions last_weights bodyweight routines user_settings; do
  rows=$(awk -v t="COPY public.$t " 'index($0,t)==1{f=1;next} f&&/^\\\.$/{f=0} f{n++} END{print n+0}' "$OUT/public.sql")
  echo "  $t: $rows rader"
done
ls -lh "$OUT" | awk 'NR>1{print "  " $9 ": " $5}'
