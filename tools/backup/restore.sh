#!/usr/bin/env bash
# Restore a decrypted dump into an EMPTY Supabase project (TARGET_DB_URL).
# Usage: TARGET_DB_URL=... restore.sh database.dump
# Refuses to run if the target already has tables, so it cannot overwrite a live site.
set -euo pipefail
: "${TARGET_DB_URL:?}"
dump=${1:?Usage: restore.sh database.dump}
sql() { psql "$TARGET_DB_URL" -X -q -At -v ON_ERROR_STOP=1 "$@"; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

existing=$(sql -c "select (select count(*) from pg_class where relnamespace='public'::regnamespace and relkind in ('r','p','v')) + (select count(*) from auth.users)")
[ "$existing" = 0 ] || { echo "Refusing: the target project is not empty." >&2; exit 1; }

# New Supabase projects grant anon/authenticated access to every new object.
# Switch that off first, or restored objects would be more open than the originals.
# The original defaults are put back from the dump at the end.
sql <<'SQL'
alter default privileges in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges in schema public revoke all on sequences from anon, authenticated, service_role;
alter default privileges in schema public revoke all on functions from anon, authenticated, service_role;
SQL

# Logins first: public tables reference them. Sessions are left out on purpose.
for table in users identities mfa_factors; do
  pg_restore --exit-on-error --single-transaction --no-owner --data-only --schema=auth --table="$table" --dbname="$TARGET_DB_URL" "$dump"
done
pg_restore --list --schema=public "$dump" |
  grep -vE '^;| SCHEMA - public | (COMMENT|ACL) - SCHEMA public | DEFAULT ACL .* supabase_admin$' > "$work/list"
pg_restore --exit-on-error --single-transaction --no-owner --use-list="$work/list" --dbname="$TARGET_DB_URL" "$dump"
echo "Restore complete."
