# Backup and Restore

BeenAround stores its server-side travel history and account state in SQLite. The operator is responsible for backups, retention and recovery. The application does not currently provide a scheduled backup service or an administrative restore interface.

The procedures below are manual operational runbooks for the Docker deployment. They have not yet been validated through a complete end-to-end recovery drill.

## What to preserve

| Asset | Default location or source | Recovery purpose |
| --- | --- | --- |
| SQLite database | `data/beenaround.db` on the host, `/data/beenaround.db` in the backend | Accounts, password hashes, sessions, travel records, associations, preferences, instance settings and shared catalogs |
| Environment configuration | `.env` or the selected environment file | Authentication configuration, secrets, origins and deployment settings |
| Aviation snapshots | `data/catalogs/` | Reference catalog initialization if needed |
| Application release | Git commit and corresponding build artifacts | Compatibility with the saved database schema |
| External infrastructure configuration | Operator-managed | Reverse proxy, TLS, networking and access restrictions |

The host paths above assume the default Compose configuration. Resolve `BEENAROUND_DATA_DIR`, `BEENAROUND_CATALOG_DIR` and `BEENAROUND_ENV_FILE` before running any procedure. Preserve the Compose interpolation configuration as well as the backend environment file if they differ.

Record the backup time in UTC, source instance, source revision, application version and Alembic revision. Preserve locally modified deployment files. Source-based builds are not fully reproducible: retaining the matching images in protected storage provides a stronger recovery option than recording the Git commit alone.

### Personal exports are not instance backups

| Data | Instance database backup | Personal JSON export | Aviation snapshots |
| --- | --- | --- | --- |
| Accounts, password hashes and sessions | Yes | No | No |
| Personal travel records and Trip associations | All users | Exporting user | No |
| Personal preferences | All users | Exporting user | No |
| Instance settings | Yes | No | No |
| Shared catalogs | Complete database contents | Referenced records only | Airport and airline records |
| Deployment configuration and secrets | Preserve separately | No | No |

Personal export and import support portability between accounts and installations. Import resolves references against the destination catalogs and applies its own conflict and merge rules. It does not reconstruct the original server. Aviation snapshots populate empty reference catalogs; they do not recover user data.

See [Personal Data Export](../features/personal-data-export.md) and [Personal Data Import](../features/personal-data-import.md).

## SQLite consistency

Do not copy an active database file using `cp`, `rsync` or a generic file synchronization tool. Committed changes may reside in a journal or WAL file, and concurrent writes can make a raw copy inconsistent.

The application enables foreign keys and a 5000 ms busy timeout on SQLite connections. It does not explicitly configure journal mode. A test that enables WAL does not establish the journal mode of a deployed instance.

Use SQLite's Online Backup API to create a consistent database image, even for an offline backup. This avoids relying on assumptions about journal mode or the presence of sidecar files. A filesystem snapshot is another option only if its consistency and recovery properties have been established.

The database directory must remain writable by the backend runtime user (`10001:10001` in Docker), including any SQLite journal files. Use local storage with appropriate SQLite locking semantics.

## Manual backup

Run the following examples from the repository root on the Docker host. They assume the default `.env` and `./data` paths, a built backend image, and a POSIX shell. Adapt them to the actual deployment before execution. Use a protected destination outside the live data directory, with enough free space for the backup and temporary files.

### Offline backup (recommended baseline)

Schedule maintenance and prevent external access. Stop the application and any other processes that can write to the database, including standalone migration or catalog import commands.

```bash
docker compose stop beenaround-web beenaround-api beenaround-migrate
docker compose ps -a
```

Confirm that no other writers remain. Do not remove the data directory or its sidecar files.

Create a private backup directory and capture deployment metadata:

```bash
umask 077
BACKUP_DIR="$PWD/backups/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$PWD/backups"
mkdir "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
git rev-parse HEAD > "$BACKUP_DIR/source-revision.txt"
cp .env "$BACKUP_DIR/deployment.env"
chmod 600 "$BACKUP_DIR/deployment.env"
```

Confirm that the recorded source revision corresponds to the running release, rather than a newer checkout. Record image identifiers and preserve matching images separately when required. Save any custom Compose or proxy configuration and the aviation snapshots in protected backup storage. Do not publish the environment file or resolved Compose configuration in logs.

The following command uses Python from the existing backend image. It runs a separate, non-root container, bypasses the normal API command and does not start dependencies. The backup directory must be writable by UID 10001; the example uses `sudo` on a Linux Docker host.

```bash
sudo chown 10001:10001 "$BACKUP_DIR"
docker compose run --rm --no-deps -T \
  -v "$BACKUP_DIR:/backup" \
  beenaround-api python - <<'PY'
import os
import sqlite3
from contextlib import closing
from pathlib import Path

source = Path('/data/beenaround.db')
target = Path('/backup/beenaround.db')
temporary = target.with_suffix('.db.partial')
os.umask(0o077)
if not source.is_file():
    raise SystemExit('Source database does not exist')
if target.exists() or temporary.exists():
    raise SystemExit('Backup destination already exists')
try:
    with closing(sqlite3.connect(source.as_uri() + '?mode=ro', uri=True, timeout=30)) as src:
        with closing(sqlite3.connect(temporary, timeout=30)) as dst:
            src.backup(dst, pages=128, sleep=0.25)
            if dst.execute('PRAGMA integrity_check').fetchall() != [('ok',)]:
                raise RuntimeError('Integrity check failed')
            if dst.execute('PRAGMA foreign_key_check').fetchone() is not None:
                raise RuntimeError('Foreign key check failed')
            revisions = dst.execute('SELECT version_num FROM alembic_version').fetchall()
            if not revisions:
                raise RuntimeError('Missing Alembic revision')
    temporary.rename(target)
    print('Backup complete; Alembic revisions:', revisions)
finally:
    temporary.unlink(missing_ok=True)
PY
```

Use a new directory for every invocation and do not run overlapping jobs. If the command fails, do not treat the directory as a completed backup. Investigate the failure before retrying. Record the reported migration revision and verify that the database belongs to the intended instance.

Return the backup directory to the operator's ownership when appropriate and protect all files before replication. Restart the unchanged deployment:

```bash
docker compose up -d --no-build --pull never
docker compose ps -a
```

Compose may run the migration and catalog initialization service before the API starts. Do not combine this backup procedure with an unreviewed application upgrade. Check the service logs and verify normal application access.

### Online backup

The same database backup command can run while the API is serving requests. SQLite coordinates the database copy with concurrent transactions. Skip the stop and restart steps, but use a fresh protected destination and the same verification process.

Do not run schema migrations, change the deployment configuration or replace the database during the backup. Heavy write activity can delay completion. The backup API does not provide a coordinated snapshot of external files or configuration, so capture those separately under controlled conditions.

Neither procedure implements scheduling, encryption, replication or failure alerts. These remain operator responsibilities.

## Verify and retain backups

Before marking a backup successful, confirm that:

- The database backup command completed and produced a nonempty file.
- `PRAGMA integrity_check` returned `ok` and `PRAGMA foreign_key_check` returned no rows.
- The recorded Alembic revision matches the intended release.
- The required configuration, secrets and release artifacts are recoverable.
- A protected off-host copy exists and its transfer has been verified.

Integrity checks do not prove application compatibility, correct source selection or complete recovery. Checksums can detect accidental transfer corruption but do not authenticate a backup unless independently protected.

Choose backup frequency and retention according to the acceptable data loss (recovery point objective, RPO) and acceptable downtime (recovery time objective, RTO). BeenAround does not prescribe numerical targets. Test restoration periodically and record the actual recovery time.

## Restore an existing instance

Restoring a database replaces the entire instance state, not just one user's records. Changes after the backup point may be lost. Prefer a rehearsal in an isolated environment before replacing production data.

### Prepare recovery

Identify the backup, its schema revision, matching release and expected data loss. Verify the backup and recover the associated configuration and secrets. Keep external traffic blocked throughout recovery. Stop all writers:

```bash
docker compose stop beenaround-web beenaround-api beenaround-migrate
docker compose ps -a
```

Ensure that no standalone containers, local backend processes or maintenance commands are using the database. Preserve the current database, any `-wal`, `-shm` or `-journal` files, and current configuration together in a separate restricted recovery directory before replacing anything.

### Replace the database

The following example assumes the default host data directory. Set `RESTORE_DB` to the verified standalone database image produced by the backup API. The recovery directory must be on the same filesystem as the live database for the final rename to be atomic.

```bash
# Set this to the actual verified backup file before running.
RESTORE_DB=/secure/backups/selected/beenaround.db
DATA_DIR="$PWD/data"
RECOVERY_DIR="$DATA_DIR/pre-restore-$(date -u +%Y%m%dT%H%M%SZ)"
```

Run the following block only after confirming the paths and stopping all writers. It stages the replacement before moving the original files. If any step fails, keep the application stopped and inspect the preserved files before proceeding.

```bash
(
  set -eu
  test -s "$RESTORE_DB"
  sudo mkdir -m 700 "$RECOVERY_DIR"
  sudo test ! -e "$DATA_DIR/beenaround.db.restore"
  sudo install -m 600 -o 10001 -g 10001 \
    "$RESTORE_DB" "$DATA_DIR/beenaround.db.restore"
  for suffix in '' -wal -shm -journal; do
    file="$DATA_DIR/beenaround.db$suffix"
    if sudo test -e "$file"; then
      sudo mv "$file" "$RECOVERY_DIR/"
    fi
  done
  sudo mv "$DATA_DIR/beenaround.db.restore" "$DATA_DIR/beenaround.db"
)
```

Never attach old journal or WAL files to a restored database. The preserved recovery directory is sensitive and should be removed or moved to protected storage after recovery is accepted.

Restore the matching deployment configuration and release before starting Compose. Do not start a newer migration runner against the only recovery copy. If a forward migration is necessary, first preserve an untouched copy of the restored database and follow [Updating](updating.md).

```bash
docker compose up -d --no-build --pull never
docker compose ps -a
docker compose logs --tail=100 beenaround-migrate beenaround-api beenaround-web
```

These commands assume the correct images are already available. Otherwise, load the preserved images or build the matching source release before startup. A successful migration service exits with code zero; the API and Web services should remain running.

## Recover on a new host

Install Docker and Compose, obtain the matching source revision and images, and recreate the deployment configuration. Prepare the persistent data directory with ownership `10001:10001` and restrictive permissions. Place the verified database image there before starting the stack. Restore the catalog snapshots if available, particularly if any reference catalog is empty.

Existing populated city and aviation catalogs are skipped by the initializer. This is not a repair or completeness check. Missing or invalid snapshots can block startup when the corresponding aviation catalog is empty.

Recreate the reverse proxy, TLS and network access controls. If the origin changes, update the public URL and trusted CSRF origins consistently. See [Docker Deployment](docker.md) and [Configuration](configuration.md).

Keep a recovery rehearsal private and separate from the live instance. Use a separate Compose project, data directory, bind port and environment file. Do not expose restored production credentials or personal data to unauthorized users.

## Post-restore validation

| Check | Expected result |
| --- | --- |
| Database integrity | Integrity check passes; no foreign key violations |
| Schema | Alembic revision matches the intended release |
| Startup | Migration service succeeds; API and Web are running |
| Health | `GET /api/v1/health` responds |
| Authentication | Login, session restoration and logout work on supported clients |
| Authorization | Users cannot access other users' records |
| Instance settings | Name, description and registration policy match the recovery point |
| Personal data | Representative visits, residences, flights, Trips, associations and wishlist entries are present |
| Preferences and derived views | Preferences, Map and Statistics behave as expected |
| Writes | Authorized test-account create, update and delete operations succeed |
| Logs | No persistent database, migration, permission or locking errors |

A healthy HTTP endpoint does not prove that the database is usable. Check persistence-backed operations before restoring traffic.

Restoring an older database can restore previously revoked sessions, deleted accounts, older password hashes or an earlier registration policy. Review these security implications before reopening access, particularly after a compromise. Changing the JWT signing key invalidates tokens signed with the previous key but does not by itself revoke all persisted Web or mobile refresh sessions. Use appropriate account and session management procedures.

## Failed upgrades

Take a verified backup before applying migrations. A failed migration or catalog initialization can leave earlier operations committed; do not assume the entire startup sequence is atomic. Preserve logs and inspect the actual schema revision before retrying.

When rollback requires restoring data, recover the pre-upgrade database together with its compatible application release. Alembic downgrade is not a substitute for a verified backup and may not reverse data transformations safely.

## Security and operational limitations

Backups contain private travel histories, password hashes and session-related data. Protect them as production data. Encrypt copies at rest and in transit, keep recovery keys separately, restrict access and maintain at least one recoverable copy outside the application host. Never commit databases, snapshots containing personal data, secrets or recovery archives to Git.

Account deletion does not erase historical backups. Define retention and secure disposal policies, and account for previously deleted records when restoring an older copy.

There is no identified built-in backup scheduler, retention manager, restore workflow or backup alerting service. Migration and referential-integrity tests do not establish disaster recovery readiness. The manual procedures in this guide still require end-to-end validation, including recovery on a clean host and rollback after a failed upgrade.

## Related documentation

- [Docker Deployment](docker.md)
- [Configuration](configuration.md)
- [Updating](updating.md)
- [Troubleshooting](troubleshooting.md)
- [Privacy](../features/privacy.md)
