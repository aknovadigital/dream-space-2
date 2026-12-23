# Backups

`.github/workflows/backup.yml` runs daily at about 02:17 India time and can be started by hand
(GitHub > Actions > Daily backup > Run workflow). It:

1. dumps the database (all website tables, logins, access rules) without changing it;
2. encrypts the dump and stores it in the private Cloudflare R2 bucket `dream-space-backups`;
3. downloads that stored copy and restores it into a throwaway database, then compares row counts,
   permissions, access rules and functions with the live site;
4. copies all photos and videos to the same bucket. Photos are never deleted there;
5. once everything above has passed, keeps the newest 14 database backups and deletes older ones
   (change `KEEP` in the workflow).

If any step fails, the run fails and GitHub emails whoever last edited the schedule.

## One-time setup

**Cloudflare > R2**
- Create a bucket `dream-space-backups`. Leave public access off.
- Create an API token: *Object Read only*, limited to `dream-space-media`.
- Create a second API token: *Object Read & Write*, limited to `dream-space-backups`.

**GitHub > repository Settings > Secrets and variables > Actions > New repository secret**

| Secret | Value |
|---|---|
| `SUPABASE_DB_URL` | Supabase > Connect > **Session pooler** string, with the database password filled in. The "Direct connection" string does not work from GitHub. |
| `BACKUP_PASSPHRASE` | A new random passphrase, 20+ characters |
| `MEDIA_KEY_ID`, `MEDIA_SECRET` | The read-only token's access key ID and secret |
| `BACKUP_KEY_ID`, `BACKUP_SECRET` | The read-and-write token's access key ID and secret |

**Save the passphrase in a password manager as well.** GitHub never shows it again, and without it no
backup can be opened. Never put any of these values in this repository: it is public.

The schedule only runs once this workflow is on the `main` branch.

## Restoring

Needs `gpg` and the PostgreSQL 17 client tools.

1. Create a **new, empty** Supabase project. The script refuses a project that already has data.
2. Download the wanted file from `dream-space-backups/database/`.
3. Decrypt it: `gpg --output database.dump --decrypt FILE.dump.gpg`
4. Restore it: `TARGET_DB_URL='session pooler string of the new project' tools/backup/restore.sh database.dump`
5. Point `config.js` at the new project (URL, publishable key and the anon JWT), redeploy the edge
   functions and set their secrets.
6. If photos were lost, copy `dream-space-backups/photos/` back into `dream-space-media`.

Passwords keep working; everyone has to sign in again. Delete the decrypted file afterwards.

## Limits

- Up to a day of changes can be lost between backups.
- Not included: edge function code and secrets, and Supabase dashboard settings.
- GitHub pauses schedules in public repositories after 60 days without repository activity, and
  emails first. Re-enable it under Actions > Daily backup.
- A mistake must be noticed within the last 14 backups (about two weeks) to be recoverable.
