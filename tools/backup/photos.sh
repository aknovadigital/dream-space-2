#!/usr/bin/env bash
# Copy every photo/video to the backup bucket. Nothing is ever deleted there, so
# a photo removed from the site by mistake can still be recovered.
set -euo pipefail
: "${R2_ENDPOINT:?}" "${MEDIA_KEY_ID:?}" "${MEDIA_SECRET:?}" "${BACKUP_KEY_ID:?}" "${BACKUP_SECRET:?}" "${BACKUP_BUCKET:?}"
media=${MEDIA_BUCKET:-dream-space-media}
[ "$media" != "$BACKUP_BUCKET" ] || { echo "Backup bucket must differ from the media bucket." >&2; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
export AWS_DEFAULT_REGION=auto AWS_REQUEST_CHECKSUM_CALCULATION=when_required AWS_RESPONSE_CHECKSUM_VALIDATION=when_required
from() { AWS_ACCESS_KEY_ID=$MEDIA_KEY_ID AWS_SECRET_ACCESS_KEY=$MEDIA_SECRET aws --endpoint-url "$R2_ENDPOINT" "$@"; }
to() { AWS_ACCESS_KEY_ID=$BACKUP_KEY_ID AWS_SECRET_ACCESS_KEY=$BACKUP_SECRET aws --endpoint-url "$R2_ENDPOINT" "$@"; }

from s3 sync "s3://$media" "$work" --only-show-errors
total=$(find "$work" -type f | wc -l)
[ "$total" -gt 0 ] || { echo "No media found: check the media key and bucket." >&2; exit 1; }
to s3 sync "$work" "s3://$BACKUP_BUCKET/photos" --size-only --only-show-errors
left=$(to s3 sync "$work" "s3://$BACKUP_BUCKET/photos" --size-only --dryrun)
[ -z "$left" ] || { echo "Some media did not reach the backup bucket." >&2; exit 1; }

# Every file the database refers to should exist.
missing=0
if [ -n "${TEST_DB_URL:-}" ]; then
  while IFS= read -r path; do [ -f "$work/$path" ] || missing=$((missing+1)); done < <(psql "$TEST_DB_URL" -X -At -v ON_ERROR_STOP=1 -c "
    select distinct (e->>'bucket')||'/'||(e->>'path') from (select media from public.ds_v2_properties union all select media from public.ds_v2_property_submissions) m,
    jsonb_array_elements(case when jsonb_typeof(media)='array' then media else '[]' end) e where e->>'bucket' is not null and e->>'path' is not null")
fi
[ "$missing" = 0 ] || echo "::warning::$missing media file(s) listed on properties are missing from storage."
echo "Media backed up and checked ($total files)."
