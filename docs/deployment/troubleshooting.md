# Troubleshooting BeenAround

This guide covers the source-based Docker Compose installation. Diagnose the failing layer before changing configuration, rebuilding images, or modifying persistent data. Most startup failures can be isolated through container state, migration logs, and requests to the public Web endpoint.

See [Docker Deployment](docker.md), [Configuration](configuration.md), [Backup and Restore](backup-restore.md), and [Updating](updating.md) for installation and recovery procedures.

The commands below are manual diagnostic procedures, not an automated support utility. They have not been validated as a complete troubleshooting runbook against a deployed instance.

## Start with the failing layer

Run Compose commands from the deployment directory, using the same project, environment file, and Compose options used to start the installation. Examples assume the default local Web endpoint, `http://127.0.0.1:8080`. Substitute the actual endpoint when necessary.

```bash
docker compose ps -a
docker compose logs --tail=100 beenaround-migrate
docker compose logs --tail=100 beenaround-api
docker compose logs --tail=100 beenaround-web
```

The expected service state is:

| Service | Expected state | Responsibility |
| --- | --- | --- |
| `beenaround-migrate` | Exited successfully | Schema migrations followed by reference catalog initialization |
| `beenaround-api` | Running and healthy | REST API and database access |
| `beenaround-web` | Running | Flutter Web assets and Nginx API proxy |

An exited migration container with exit code zero is normal. It is not a long-running service. A nonzero exit code requires investigation before starting the API against that database.

Check the HTTP endpoints independently of the Flutter interface:

```bash
curl -i http://127.0.0.1:8080/api/v1/health
curl -i http://127.0.0.1:8080/api/v1/setup/status
```

The health endpoint returns `{"status":"healthy"}`. The setup endpoint must return a JSON object containing a boolean `setup_required`. Health alone does not establish database readiness.

| Observation | Investigate first |
| --- | --- |
| No Web response | Published port, container state, firewall or proxy |
| Web loads but API returns 502 | API process and internal proxy connectivity |
| Health succeeds but setup fails | Database access, schema and application logs |
| Setup succeeds but login fails | Credentials, account state, cookies or mobile authentication |
| Login succeeds but a feature fails | Endpoint response, authorization, input and relevant data |

Record the failure time, application release and affected operation before restarting anything. Restarting may remove useful runtime evidence without addressing the cause.

## Docker startup and configuration

### Containers fail to start

Check the migration service first. The API depends on its successful completion, and the Web service depends on API health. Inspect the first error rather than repeatedly restarting dependent services.

```bash
docker compose config --quiet
docker compose images
docker compose ps -a
```

Configuration validation checks Compose syntax and interpolation, not the backend's Pydantic settings or the contents of catalog archives. Avoid sharing the output of an unrestricted `docker compose config`, which can contain secrets.

If an image is missing, verify that the intended source revision has been built. Follow the deployment or update guide rather than pulling unrelated images. The current distribution builds backend and Web images locally.

### Backend rejects its settings

The production configuration requires debug mode to be disabled, a secret of at least 32 UTF-8 bytes, nonempty HTTPS CSRF origins, and an empty CORS origin list. A configured public URL must be included among the allowed CSRF origins. Origins must not contain application paths, credentials, query strings or fragments.

Check the actual deployment environment file and any shell overrides locally. Do not print secret values. `BEENAROUND_ENV_FILE` selects the backend environment file; Compose interpolation also depends on its own environment and `--env-file` options.

After correcting configuration, recreate the affected containers using the deployment procedure. A restart alone does not reload environment variables from a changed file. Do not switch a public installation to development mode to bypass production validation.

### Build fails

Inspect the first failing Docker build step. Check network access to dependency sources, disk space, the selected source revision, Python dependencies, Flutter SDK availability and the committed Flutter lockfile. The Web build uses Flutter 3.44.8 and enforces the dependency lockfile; the backend uses Python 3.12.

Do not remove the lockfile or change dependency constraints simply to obtain a successful build. Preserve the running release and follow [Updating](updating.md) when rebuilding an existing installation.

## SQLite storage and permissions

The Compose services use `sqlite:////data/beenaround.db`, with `/data` mapped to `BEENAROUND_DATA_DIR` (default `./data`). The backend runs as UID/GID `10001:10001`.

If the API is running, inspect the mount from its runtime environment:

```bash
docker compose exec beenaround-api id
docker compose exec beenaround-api ls -ld /data
docker compose exec beenaround-api ls -l /data/beenaround.db
```

On the host, check the actual configured data directory and available space. For the default layout:

```bash
ls -ld ./data
ls -l ./data/beenaround.db
df -h ./data
```

A missing file, unexpected empty instance, or setup screen after an update may indicate a different mount rather than lost data. Confirm the original database location before completing setup or creating records. Do not overwrite an existing database with a newly initialized one.

For permission failures, verify directory traversal, ownership and write access to the database directory as well as the database file. SQLite may need to create journal files beside the database. Correct the specific permissions for the runtime user; do not use `chmod 777` or run the backend as root to bypass the problem.

### Database is locked

The engine enables foreign keys and sets `busy_timeout=5000`. Selected write operations acquire a write reservation with `BEGIN IMMEDIATE`. These measures do not eliminate contention between concurrent writers.

Check for long-running imports, migration processes, external SQLite tools or another instance using the same database. Allow legitimate operations to finish where possible. Do not disable foreign keys, delete journal files, or repeatedly submit a write whose outcome is uncertain.

The application does not explicitly configure WAL mode. A WAL-mode test is not evidence that the deployed database uses WAL. Inspect the actual journal mode when investigating storage issues.

### Suspected corruption

Restrict access and stop all writers before recovery. Preserve the original database and associated journal files. Use the integrity and foreign-key checks described in [Backup and Restore](backup-restore.md), preferably against a consistent copy. A successful `SELECT 1` is not an integrity check.

Never delete the active database as a troubleshooting shortcut. Restore a verified backup with a compatible release if recovery is necessary.

## Migration failures

The migration service runs `alembic upgrade head` before catalog initialization. These are separate operations; successful migrations do not imply successful catalog initialization.

Inspect the migration logs for the failing revision or initialization step. If the API is running, the following commands inspect its database revision and the migration scripts in that image:

```bash
docker compose exec beenaround-api alembic current
docker compose exec beenaround-api alembic heads
```

If the API cannot start, use the failed migration logs first. Do not launch an additional migration process merely to obtain diagnostics.

The migration environment temporarily disables SQLite foreign-key enforcement for migration work, checks for violations afterwards and restores enforcement. SQLite DDL is not guaranteed to roll back as a single transaction. A failed migration can therefore leave a partially changed schema.

Before retrying, establish which operations completed, preserve a recovery copy and inspect the migration involved. Do not use `alembic stamp head` to conceal a mismatch or assume that a downgrade will recover the previous state. Follow the rollback procedure in [Updating](updating.md).

## Reference catalog initialization

Countries are seeded through migrations. The packaged city dataset is imported when the city catalog is empty. Empty aviation catalogs require the separately provisioned `airports.zip` and `airlines.zip` snapshots in the configured catalog directory.

The migration service mounts that directory at `/catalogs` and passes it explicitly to the initializer. The default host directory is `./data/catalogs`.

| Symptom | Check |
| --- | --- |
| Country catalog missing | Country seed migration and database revision |
| City initialization fails | Packaged dataset, validation error and database permissions |
| Aviation archive not found | Configured host directory, filenames and runtime read access |
| Archive rejected | Expected JSON member, required fields, IDs and validation errors |
| Existing catalog not refreshed | Initialization skips nonempty catalogs by design |
| Airport or airline missing in search | Actual catalog coverage, not just initialization success |

Each aviation catalog import has its own transaction. A failure in the airline import does not necessarily undo a completed airport import. Review the initialization report before retrying.

Use normalized snapshots produced by the supported export utility. Do not substitute arbitrary upstream ZIP files, truncate reference tables, or change catalog identifiers to force initialization. Personal records can reference those identifiers. Catalog refresh and repair are distinct from first-run initialization.

## Initial setup and instance settings

A server reporting `setup_required: true` requires initial administrator setup. If this appears unexpectedly on an established installation, check the database mount and revision before proceeding.

Public registration is controlled by persisted instance settings and is unavailable before setup. A disabled registration option is not a connectivity failure. Check the administrative setting rather than changing authentication configuration.

Warnings about missing or unreadable persistent instance settings warrant checking migration state and database access. The administrative overview can fall back to the deployment application name, but this fallback does not repair the missing settings.

## Network and reverse proxy

The default published Web address is `127.0.0.1:8080`. The API listens internally on port 8000 and is not published directly by the default Compose configuration. Nginx forwards `/api/` requests to `beenaround-api:8000`.

For remote access, check the configured bind address, host firewall, DNS, TLS certificate and external reverse proxy. Keep the API behind the Web proxy and use HTTPS for production. The client server URL is an HTTP or HTTPS origin, not a URL ending in `/api/v1`.

Compare the local Web endpoint with the externally accessible origin. If local requests succeed but remote requests fail, investigate the external routing layer before changing the backend.

| Response | Possible explanation |
| --- | --- |
| Connection refused | Service stopped, wrong port or bind address |
| Certificate failure | Invalid, expired or untrusted certificate, or hostname mismatch |
| 502 Bad Gateway | Proxy cannot reach its upstream |
| 504 Gateway Timeout | Upstream response exceeded a proxy timeout |
| HTML instead of API JSON | Incorrect routing, proxy error page or wrong server |
| 413 Payload Too Large | Proxy or API request-size limit |

Nginx uses a 20 MB request-body limit, a 10-second upstream connection timeout and 60-second upstream send/read timeouts. Additional reverse proxies can impose their own limits. A longer client timeout does not override a shorter proxy timeout.

Do not disable certificate validation to resolve TLS failures. Correct the certificate chain, hostname or trusted CA configuration.

## Authentication and browser security

Web authentication uses the HttpOnly `beenaround_session` cookie scoped to `/api/v1`, with SameSite=Lax. The cookie is Secure outside development. The browser HTTP adapter enables credentials; native platforms use Dio's default adapter and mobile bearer authentication.

### Login succeeds but subsequent Web requests fail

Inspect the browser's Network and cookie diagnostics locally. Verify that the cookie was accepted and sent to the correct origin and API path. Check HTTPS, browser cookie restrictions and session expiration. Do not copy cookie values into a support report.

A production cookie may not work over an insecure HTTP deployment. Use the intended HTTPS origin rather than weakening cookie attributes.

### HTTP 401

A protected request can fail because its session or credentials are missing, expired, revoked or otherwise invalid.

For Web requests associated with the current authenticated session, the interceptor invalidates that session. Web does not use mobile refresh tokens.

On native clients, eligible protected requests with replayable bodies can be retried once using refreshed credentials or a newer token already obtained by the client. Multipart bodies and streams are not replayed. An unauthorized refresh or a repeated 401 with the current token can invalidate the session. Other refresh failures propagate the original error without necessarily signing the user out.

The interceptor scopes authentication handling to the configured BeenAround API origin and path, excludes authentication endpoints and public instance information, and uses session-generation checks to prevent stale responses from affecting a newer login. It does not provide general retries for network failures or server errors.

For mobile login returning 503, verify the signing secret configuration. Do not rotate the secret as a routine diagnostic step; rotation affects previously signed access tokens.

### HTTP 403, CSRF and CORS

A 403 is not always a permissions problem. Unsafe requests carrying the session cookie are checked against configured CSRF origins. Origin takes precedence over Referer; an invalid supplied Origin does not fall back to Referer. Missing or untrusted origins are rejected with `Invalid request origin.`

Check the browser's actual origin, including scheme and nondefault port. Compare it with the normalized allowed origins. The CSRF check also applies when a bearer credential is present alongside the session cookie.

CORS controls browser cross-origin access; it does not replace CSRF or authorization. The production deployment expects same-origin Web access and rejects a nonempty CORS allowlist. Local cross-origin Flutter development requires explicit configuration as described in [Configuration](configuration.md).

For an administrative 403, the client revalidates the authenticated identity when the request belongs to the current session. This can reflect a changed administrator role. It does not automatically retry the denied operation or grant privileges.

Never disable CSRF, broaden origins indiscriminately, or bypass authorization to make a request succeed.

## Client connectivity and error messages

The server probe checks the health response and then the setup-status contract. Its four results are `ready`, `setupRequired`, `incompatible` and `unavailable`.

An incompatible result can indicate an unexpected JSON structure, malformed response or a non-5xx HTTP error. Timeouts, connection failures, certificate errors and HTTP 5xx responses are classified as unavailable. An incompatible result is not proof of a version mismatch: there is no explicit minimum-version negotiation.

The generic API error mapper intentionally presents short messages rather than raw server exceptions:

| Condition | Generic error type |
| --- | --- |
| Connection error | `connection` |
| Connection, send or receive timeout | `timeout` |
| 401 | `unauthorized` |
| 403 | `forbidden` |
| 404 | `notFound` |
| 422 | `validation` |
| HTTP status >= 500 | `server` |
| Other HTTP response | `unknown` with status code |
| Other Dio failure | `unknown` |

The `conflict` type exists, but the generic mapper does not map HTTP 409 to it. Feature-specific handling may provide more precise feedback. Inspect the relevant endpoint contract before interpreting a generic error message.

The default client timeouts are 10 seconds for connection and 15 seconds for send and receive. Some operations, including personal data import, use longer operation-specific timeouts.

After a Web update, reload the application if old assets appear to remain in use. Check the deployed release and browser cache before clearing site data, which may affect the current session and local preferences. Update native clients and the server in a coordinated manner; a successful probe does not establish compatibility with every feature.

## Personal data operations

Personal export and import operate on the authenticated user's portable travel data. They are not database backup or instance recovery mechanisms.

| Failure | Recommended investigation |
| --- | --- |
| Export fails with 500 or 503 | Integrity or database availability; inspect sanitized server logs |
| Export appears successful but no file is found | Browser download or native share destination; handoff is not proof of durable storage |
| Import returns 413 | File exceeds the 20 MiB API limit or an upstream proxy limit |
| Import returns 415 | Unsupported content type or content encoding |
| Import returns 422 | Invalid document, unsupported format or schema validation failure |
| Import returns 409 | Blocked plan or stale preview; inspect the structured response and preview again |
| Import times out | Check proxy timeouts and actual imported records before retrying |

Import requires a preview followed by confirmation of the same document and options. The server recomputes the plan and rejects stale or blocked imports. Do not edit portable identifiers or bypass preview validation to force a conflicting import.

If a mutation times out or the connection is lost, the response may have been lost after the server committed the operation. Refresh the relevant data or revalidate account state before repeating it. This is especially important for account deletion and imports.

See [Personal Data Export](../features/personal-data-export.md), [Personal Data Import](../features/personal-data-import.md), and [Account Management](../features/account-management.md).

## Administrative diagnostics

Administrators can use Server Overview or the authenticated `GET /api/v1/admin/overview` endpoint. The response is marked `Cache-Control: no-store` and contains instance-wide aggregates rather than individual travel histories.

| Diagnostic | Interpretation and limitation |
| --- | --- |
| Application version | Installed backend package version; may be `unknown` if metadata is unavailable |
| Environment | Configured deployment environment |
| Uptime | Current API process uptime, measured with a monotonic clock |
| API operational | The API can produce the overview response |
| Database operational | A connection successfully executed `SELECT 1` |
| Database size | Primary SQLite file size; excludes auxiliary files and may be unavailable |
| User and session counts | Current aggregate counts, not an audit history |
| Travel record counts | Country visits, city visits, flights and Trips; not a full consistency check |

Migration diagnostics compare the current database revisions with the available migration graph:

| Status | Meaning |
| --- | --- |
| `up_to_date` | Current revisions equal expected heads |
| `behind` | Current revisions form a compatible earlier boundary with pending migrations |
| `unversioned` | No current revisions were found |
| `mismatch` | Unknown or incompatible revision state |
| `unknown` | Revision information could not be obtained or classified |

These diagnostics are read-only. They do not apply migrations, repair tables or verify the entire schema.

When database connectivity is unavailable, the overview service can return partial information with null aggregates and unknown migration status. Aggregate query failures can instead produce HTTP 503. Since administrative authentication itself depends on database access, the overview may be inaccessible during an outage. Use host and container diagnostics in that case.

## Failed updates

Check the source revision, image IDs, migration exit status and persistent mount. Current image tags can be reused by different builds, so the tag alone does not identify the running source revision.

Keep traffic restricted if migrations fail or persistence-backed smoke tests fail. Do not restart an older API against a potentially upgraded schema. Restore the matching pre-update database and application release when rollback is required. See [Updating](updating.md) for the controlled update sequence.

## Collecting diagnostic information

Docker logs, Uvicorn output, Nginx logs and Alembic output are the primary operational evidence. Application-specific warnings also cover registration, instance settings, migration diagnostics and administrative aggregate failures. No custom centralized exception handler was identified in the current backend.

For a reproducible report, collect:

- Source commit, backend and client versions, image IDs and Alembic revision.
- Deployment environment, platform and relevant proxy topology without private host details.
- Timestamp, affected operation, expected result and actual result.
- HTTP status, sanitized error detail and a short relevant log excerpt.
- Whether the problem affects all users, one account or one client platform, without identifying individuals.

Inspect all material before sharing it. Remove credentials, authorization headers, cookies, signing secrets, personal identifiers, travel locations, request bodies and private infrastructure details. Do not attach `.env`, databases, personal exports, full browser HAR captures or unreviewed container inspection output. Even aggregate metrics may reveal information about a small private instance.

## Current limitations

The public health endpoint is process-level rather than database-aware readiness. The administrative overview provides on-demand diagnostics, not continuous monitoring. No dedicated structured logging pipeline, request correlation mechanism, automated diagnostic bundle or integrated alerting has been established in the inspected implementation.

Operators should configure appropriate host monitoring, disk-space alerts and Docker log retention. Database-aware readiness, structured logging and sanitized diagnostic reports are possible future improvements, not requirements of the current deployment contract. External metrics and tracing infrastructure are optional operational choices.

Backup, restore and rollback procedures still require end-to-end validation. A healthy container, successful migration status or passing connectivity probe is not a substitute for application-level smoke tests and a tested recovery procedure.
