#!/usr/bin/env bash
# Dump the public and auth schemas from SUPABASE_DB_URL (read-only) into OUT_DIR,
# with a fingerprint taken from the very same database snapshot.
set -euo pipefail
: "${SUPABASE_DB_URL:?}" "${OUT_DIR:?}"
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT_DIR"
export DUMP_FILE="$OUT_DIR/database.dump"
rm -f "$DUMP_FILE" "$OUT_DIR/source.txt"
psql "$SUPABASE_DB_URL" -X -q -v ON_ERROR_STOP=1 -v fp="$here/fingerprint.sql" -v out="$OUT_DIR/source.txt" <<'SQL'
\t on
\a
set search_path='';
begin transaction isolation level repeatable read read only;
select pg_export_snapshot() as snap \gset
\setenv SNAPSHOT :snap
\o :out
\i :fp
\o
\! pg_dump "$SUPABASE_DB_URL" --snapshot="$SNAPSHOT" --format=custom --schema=public --schema=auth --file="$DUMP_FILE.partial" && mv "$DUMP_FILE.partial" "$DUMP_FILE"
commit;
SQL
[ -s "$DUMP_FILE" ] || { echo "Database dump failed." >&2; exit 1; }
grep -q '^rows auth.users ' "$OUT_DIR/source.txt" || { echo "Fingerprint is incomplete." >&2; exit 1; }
echo "Database dumped ($(stat -c %s "$DUMP_FILE") bytes)."
