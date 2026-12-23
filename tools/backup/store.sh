#!/usr/bin/env bash
# Encrypt OUT_DIR/database.dump, store it in the backup bucket, then download and
# decrypt the stored copy to OUT_DIR/fetched.dump so the restore test uses that.
set -euo pipefail
: "${OUT_DIR:?}" "${R2_ENDPOINT:?}" "${BACKUP_BUCKET:?}" "${AWS_ACCESS_KEY_ID:?}" "${AWS_SECRET_ACCESS_KEY:?}"
[ "${#BACKUP_PASSPHRASE}" -ge 20 ] || { echo "BACKUP_PASSPHRASE must be at least 20 characters." >&2; exit 1; }
export AWS_DEFAULT_REGION=auto AWS_REQUEST_CHECKSUM_CALCULATION=when_required AWS_RESPONSE_CHECKSUM_VALIDATION=when_required
s3() { aws --endpoint-url "$R2_ENDPOINT" s3 "$@" --only-show-errors; }
key="database/dream-space-$(date -u +%Y-%m-%dT%H%M%SZ).dump.gpg"
gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 --cipher-algo AES256 --symmetric \
  --output "$OUT_DIR/stored.gpg" "$OUT_DIR/database.dump" 3<<<"$BACKUP_PASSPHRASE"
s3 cp "$OUT_DIR/stored.gpg" "s3://$BACKUP_BUCKET/$key"
s3 cp "s3://$BACKUP_BUCKET/$key" "$OUT_DIR/fetched.gpg"
gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 --decrypt \
  --output "$OUT_DIR/fetched.dump" "$OUT_DIR/fetched.gpg" 3<<<"$BACKUP_PASSPHRASE"
cmp "$OUT_DIR/database.dump" "$OUT_DIR/fetched.dump"
echo "Encrypted backup stored: $key"
