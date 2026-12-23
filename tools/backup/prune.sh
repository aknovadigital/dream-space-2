#!/usr/bin/env bash
# Keep the newest KEEP database backups and delete older ones. Counts backups, not
# days, so existing backups survive if the job stops running. Never touches photos.
set -euo pipefail
: "${R2_ENDPOINT:?}" "${BACKUP_BUCKET:?}" "${AWS_ACCESS_KEY_ID:?}" "${AWS_SECRET_ACCESS_KEY:?}"
keep=${KEEP:-14}
[[ $keep =~ ^[1-9][0-9]*$ ]] || { echo "KEEP must be a whole number above 0." >&2; exit 1; }
export AWS_DEFAULT_REGION=auto
s3() { aws --endpoint-url "$R2_ENDPOINT" s3 "$@"; }
listing=$(s3 ls "s3://$BACKUP_BUCKET/database/")
# Names start with the UTC time, so sorting by name is sorting by age.
mapfile -t names < <(awk '{print $4}' <<<"$listing" | grep -E '^dream-space-[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{6}Z\.dump\.gpg$' | sort -r)
for name in "${names[@]:keep}"; do
  s3 rm "s3://$BACKUP_BUCKET/database/$name" --only-show-errors
done
removed=$(( ${#names[@]} > keep ? ${#names[@]} - keep : 0 ))
echo "Database backups kept: $(( ${#names[@]} - removed )), removed: $removed."
