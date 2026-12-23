#!/usr/bin/env bash
# Prove a dump is restorable: restore it into the throwaway Postgres 17 at
# TEST_DB_URL and compare with the fingerprint taken from the live database.
# Usage: TEST_DB_URL=... backup-test.sh database.dump source.txt
set -euo pipefail
: "${TEST_DB_URL:?}"
dump=${1:?} source=${2:?}
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

# Imitate a brand-new Supabase project.
psql "$TEST_DB_URL" -X -q -v ON_ERROR_STOP=1 <<'SQL'
create role anon; create role authenticated; create role service_role bypassrls;
create role supabase_admin; create role supabase_auth_admin; create role dashboard_user; create role authenticator;
create schema auth; create schema extensions;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
SQL
pg_restore --list --schema=auth --schema-only "$dump" | grep -vE '^;| SCHEMA - auth ' > "$work/auth"
pg_restore --exit-on-error --schema-only --no-owner --no-privileges --use-list="$work/auth" --dbname="$TEST_DB_URL" "$dump"

TARGET_DB_URL="$TEST_DB_URL" "$here/restore.sh" "$dump"
psql "$TEST_DB_URL" -X -q -At -v ON_ERROR_STOP=1 -c "set search_path=''" -f "$here/fingerprint.sql" > "$work/restored.txt"
if ! diff <(grep . "$source") "$work/restored.txt" > "$work/diff"; then
  # Workflow logs are public: name what differs, never the values.
  echo "RESTORE TEST FAILED. Differences in:" >&2
  grep '^[<>]' "$work/diff" | awk '{print $1,$2,$3}' | sort -u >&2
  exit 1
fi
echo "Restore test passed: $(wc -l < "$work/restored.txt") checks match the live database."
