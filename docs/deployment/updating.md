# Updating BeenAround

BeenAround is currently distributed as source code and built locally with Docker Compose. Updates replace the application images while retaining the persistent database and deployment configuration. Database migrations may change stored data, so an update must be treated as a coordinated application and database operation.

This guide describes a recommended manual update procedure. An end-to-end update and rollback rehearsal has not yet been confirmed.

See [Docker Deployment](docker.md), [Configuration](configuration.md), [Backup and Restore](backup-restore.md), and [Administration](../features/administration.md).

## Distribution and versioning

The current distribution model does not require a public container registry. The operator obtains a source revision, builds the backend and web images, and starts the Compose services. There is no built-in automatic updater.

| Component | Current value | Source |
| --- | --- | --- |
| Backend package | `0.1.0` | `backend/pyproject.toml` |
| Flutter application | `0.1.0+1` | `frontend/pubspec.yaml` |
| REST API | `v1` | `backend/app/core/version.py` |
| Backend image | `beenaround-backend:0.1.0` | `compose.yaml` |
| Web image | `beenaround-web:0.1.0` | `compose.yaml` |
| Alembic head | `c8f21e7b4a63` | Migration scripts |
| Python requirement | `>=3.12` | Backend package metadata |
| Dart SDK constraint | `^3.12.2` | Flutter package metadata |
| Docker Flutter SDK | `3.44.8` | Compose build arguments |

These values describe the current source revision, not every deployed instance. The backend obtains its application version from installed package metadata and returns `unknown` if that metadata is unavailable. The API prefix is `/api/v1`.

The repository currently has no Git release tags or identified GitHub Actions workflows. Package versions and Docker tags do not uniquely identify source revisions: multiple builds can share the same version. Record the deployed Git commit and actual image IDs independently.

## Compatibility boundaries

Update the backend and web frontend together. Native clients are distributed separately and may remain on older versions after a server update.

The Flutter connectivity probe requests `GET /api/v1/health`, requiring a JSON object with `status` equal to `healthy`, then `GET /api/v1/setup/status`, requiring a boolean `setup_required` field.

| Probe result | Meaning |
| --- | --- |
| `ready` | Both contracts are accepted and setup is complete. |
| `setupRequired` | Both contracts are accepted and initial setup is required. |
| `incompatible` | Unexpected response structure, parsing failure, or an unsuccessful HTTP response below 500. |
| `unavailable` | Connectivity, timeout, cancellation, certificate, server-side HTTP failure, or another unclassified transport error. |

The probe does not negotiate versions or enforce a minimum supported server version. A successful probe does not establish compatibility with every authenticated endpoint. Keeping the same API prefix does not guarantee backward compatibility.

Database compatibility is separate from API compatibility. An older backend may not understand a newer schema even when its health endpoint responds.

## Before updating

Choose a target source commit and review changes between it and the deployed revision. Check migration scripts, dependency changes, Compose mounts, environment variables, authentication settings, catalog requirements and client contracts. Review local modifications before changing the checkout; do not discard operator configuration or untracked data.

Use a maintenance window and notify affected users. Ensure sufficient space for new images, the database backup, temporary migration files and recovery copies. Confirm that the previous application images and configuration can be recovered. Review the [backup procedure](backup-restore.md) before proceeding.

All Compose commands below run from the repository root using the same project name, environment file and interpolation settings as the existing deployment. Adapt commands consistently if the installation uses additional Compose files or custom paths.

## Standard update procedure

### 1. Record the running installation

```bash
git status --short
git rev-parse HEAD
docker compose ps -a
docker compose images
```

The checkout commit is only evidence of the deployed revision if it was recorded at deployment. Identify the actual running images rather than assuming that the current tags refer to them.

```bash
docker inspect --format '{{.Image}}' "$(docker compose ps -q beenaround-api)"
docker inspect --format '{{.Image}}' "$(docker compose ps -q beenaround-web)"
```

These commands assume both containers are running. If either is stopped, inspect the corresponding container ID from `docker compose ps -a` instead.

Record the database revision using the administrative overview or, while the API is running:

```bash
docker compose exec -T beenaround-api alembic current
docker compose exec -T beenaround-api alembic heads
```

Preserve the exact previous images before building. For example, assign unused local recovery tags to the recorded image IDs:

```bash
docker image tag <previous-backend-image-id> beenaround-backend:rollback-<deployment-id>
docker image tag <previous-web-image-id> beenaround-web:rollback-<deployment-id>
```

Replace placeholders before running these commands. Keep the matching source revision, Compose configuration, secrets and catalog snapshots. Recovery tags protect against ordinary tag replacement, not host loss or deliberate image removal. Export images to protected storage if exact offline recovery is required. Do not prune recovery images during the update.

### 2. Obtain and build the target revision

For an installation following `main`, with no conflicting local changes:

```bash
git pull --ff-only
```

Alternatively, obtain and check out an explicitly reviewed commit. Record its full identifier. Compare the target Compose file and `.env.example` with the previous release before applying configuration changes. Do not overwrite the active `.env` with the example.

```bash
docker compose build
```

Building before downtime reduces the maintenance window. Existing containers continue using their original image IDs even if local tags change. Do not recreate containers at this stage. If the build fails, resolve the failure before proceeding; the old running containers need not be interrupted.

### 3. Stop writers and back up

For the current three-service deployment:

```bash
docker compose stop beenaround-web beenaround-api beenaround-migrate
docker compose ps -a
```

Confirm that no other process, development server, migration runner or external maintenance task can write to the persistent database. Keep external access restricted throughout recovery and validation.

Create and verify an offline instance backup following [Backup and Restore](backup-restore.md). Include the previous deployment configuration and release identifiers, not just the database. Do not continue if the backup fails validation.

The current Compose database path is `/data/beenaround.db`, backed by `${BEENAROUND_DATA_DIR:-./data}` on the host. The migration and API services must use the same persistent database. Verify the resolved mount if configuration has changed.

### 4. Run initialization explicitly

```bash
docker compose run --rm --no-deps beenaround-migrate
```

The migration service runs `alembic upgrade head` followed by `python -m scripts.initialize_catalogs --aviation-catalog-dir /catalogs`. The second command runs only if Alembic succeeds. Check the command exit status and output before proceeding.

This one-off container does not replace the regular Compose migration service or satisfy its dependency condition. The regular service may execute initialization again during startup. The current initialization skips populated catalogs and Alembic does not reapply revisions already recorded as current.

Do not start the API if initialization fails. A failed migration or catalog import may have left changes in the database.

### 5. Start the updated stack

```bash
docker compose up -d --no-build --pull never
docker compose ps -a
docker compose logs --tail=100 beenaround-migrate beenaround-api beenaround-web
```

Compose requires successful completion of the migration service before starting the API and a healthy API before starting the web service. Inspect the migration service exit status as well as API health. The migration service is expected to exit successfully rather than remain running.

A plain `docker compose up` on an already running installation is not a substitute for stopping writers before migrations. Compose dependency ordering governs startup; it does not provide a database maintenance lock against existing processes.

## Database migrations

Alembic is responsible for schema changes. The FastAPI process does not apply migrations itself. The current migration runner uses the configured database URL, temporarily disables SQLite foreign-key enforcement for migration operations, checks referential integrity afterwards, and restores enforcement.

SQLite DDL and data transformations must not be assumed to roll back as one atomic operation. A failed migration requires inspection before retrying. Do not use `alembic stamp` to conceal a revision mismatch or mark an unexecuted migration as complete.

### Migration diagnostics

Administrators can inspect the database migration state through the Server Overview and `GET /api/v1/admin/overview`. The endpoint requires administrator access and returns read-only diagnostics with `Cache-Control: no-store`.

| Status | Interpretation |
| --- | --- |
| `up_to_date` | Current revision set equals the available migration heads. |
| `behind` | Current revisions form a compatible lower boundary with pending migrations. |
| `unversioned` | No current revisions were recorded and expected heads are available. |
| `mismatch` | Current revisions are unknown to the available graph or do not form a compatible migration boundary. |
| `unknown` | Diagnostics could not be completed, or expected heads are unavailable. |

Current and expected revision sets may be unavailable independently. These diagnostics do not modify the database or validate every table, row or application contract. If the overview itself returns HTTP 503, administrative metrics are unavailable; inspect server logs and database access.

## Reference catalogs

Country data is seeded through migrations. City initialization uses the packaged city dataset when the city catalog is empty. Airport and airline initialization uses external snapshots mounted at `/catalogs` when the corresponding catalog is empty.

Existing populated catalogs are not refreshed by routine startup. Updating the source or replacing snapshot files does not automatically update existing catalog records. Do not delete catalog tables or rows to force a refresh: personal records depend on their identifiers and relationships.

Migration and catalog initialization are separate operations, and each aviation catalog import has its own transaction. A successful schema migration does not establish that all catalogs were initialized successfully. Preserve the existing database and compatible snapshots, particularly for recovery onto a new host.

## Configuration changes

Review new required variables and changed defaults before startup. Preserve the signing secret unless rotation is intentional. Check public URL, CSRF origins, HTTPS, bind address, port and persistent storage paths. Compose overrides the backend database URL with the container path.

Environment changes require container recreation; restarting an existing container does not reload its environment. Database-backed instance settings remain in the database and are not replaced by editing deployment variables.

## Post-update validation

Keep access restricted until the following checks pass.

| Area | Acceptance condition |
| --- | --- |
| Compose | Migration service exited successfully; API and web services are running. |
| Health | `GET /api/v1/health` returns the expected healthy response. |
| Setup | Existing configured instance does not unexpectedly require initial setup. |
| Database | Current revisions match expected heads; integrity and foreign-key checks pass. |
| Administration | Server Overview loads and reports the expected version and migration status. |
| Authentication | Login, logout and applicable mobile session renewal work. |
| Authorization | Users cannot access other users' private records. |
| Travel data | Representative visits, residences, flights, Trips and Wishlist records remain available. |
| Catalogs | Country, city, airport and airline searches return expected results. |
| Writes | Authorized create, update and delete operations work on designated test records. |
| Derived views | Map and Statistics load correctly. |
| Clients | Web assets load after refresh; supported native clients work with the updated server. |
| Logs | No recurring migration, database, permission or application errors. |

For the default local HTTP deployment, basic connectivity can be checked with:

```bash
curl --fail --show-error http://127.0.0.1:8080/api/v1/health
curl --fail --show-error http://127.0.0.1:8080/api/v1/setup/status
```

Use the actual configured origin for other deployments. Health is a process-level check, not a database readiness guarantee. Follow the database verification procedure in [Backup and Restore](backup-restore.md).

Record the deployed commit, image IDs, migration revision, validation outcome and maintenance duration. Reopen access only after acceptance checks pass.

## Failed updates and rollback

| Failure | Response |
| --- | --- |
| Source retrieval or build fails | Keep the existing containers running; resolve the failure before maintenance. |
| Backup fails | Do not migrate; resolve the backup failure and resume the previous installation if safe. |
| Migration fails | Keep writers stopped, preserve logs and database state, assess partial changes. |
| Catalog initialization fails | Check snapshot availability, permissions and validation errors before retrying. |
| API or web startup fails | Inspect service logs, configuration, image IDs and migration state. |
| Functional validation fails | Keep access restricted and decide whether to repair forward or restore. |

A rollback is not simply a Git checkout. If migrations or new application writes changed the database, the previous release may be incompatible with its current state. Do not assume that `alembic downgrade` is safe or lossless.

For recovery to the pre-update state:

1. Stop all writers and preserve the failed installation state separately for diagnosis.
2. Restore the previous source revision and matching deployment configuration without discarding unrelated local files.
3. Restore the validated pre-update database following the recovery guide, keeping old journal files separate.
4. Restore the previous image references using the preserved image IDs or recovery tags. For the current Compose file, retag the preserved backend and web images to their expected names after verifying their IDs. Preserve the failed images separately if needed for investigation.
5. Verify the previous Compose configuration and migration head before startup. Start with `docker compose up -d --no-build --pull never --force-recreate` so existing failed-release containers are replaced.
6. Repeat the post-update validation checks before restoring access.

If the previous images are unavailable, rebuilding the matching source is an alternative, but mutable base images and dependencies may prevent an identical build. Do not start a previous backend against a newer database unless compatibility has been established.

Restoring a pre-update backup discards changes made after that recovery point, including account and security changes. If users have already resumed activity, assess that loss explicitly before choosing rollback. A forward repair may be preferable.

## Release management and limitations

The current source-based deployment is sufficient for controlled private installations. A future release process should establish immutable release identifiers, Git tags, release notes, coordinated version changes, automated backend and frontend checks, migration testing and documented client compatibility. Public image distribution and automatic updates are separate future decisions.

The current procedure does not provide zero-downtime upgrades, automated rollback, a formal client compatibility matrix or automated release publishing. The migration diagnostics and existing tests are useful safeguards but do not replace a full operational update and recovery drill.

Before relying on this procedure for a production installation, rehearse an upgrade on an isolated copy of representative data, including a failed migration and restoration of the previous release. Record the actual recovery time and any required operator intervention.
