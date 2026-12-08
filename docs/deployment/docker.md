# Docker Deployment

BeenAround runs as a self-hosted application using Docker Compose, FastAPI, SQLite and Nginx serving Flutter Web. The current distribution builds images from source. M10 established a working private deployment; unrestricted public Internet deployment has not yet been validated.

This guide covers installation and container operation. See [Configuration](configuration.md), [Backup and Restore](backup-restore.md), [Updating](updating.md) and [Troubleshooting](troubleshooting.md) for related operational procedures.

## Requirements

- A host with Docker Engine and Docker Compose v2, or an equivalent Docker Desktop installation.
- A checkout of the intended BeenAround source revision and Internet access for build dependencies.
- Persistent local storage writable by the backend container user.
- Normalized aviation snapshots for a fresh database (see Reference catalogs).
- A reachable server origin for the intended clients.

ARM64 and AMD64 builds were validated during M10. No minimum hardware specification or general performance guarantee has been established. Native iOS and Android clients are installed separately; Compose deploys the server and Web application.

## Deployment architecture

| Service | Image | Responsibility | Restart policy |
| --- | --- | --- | --- |
| `beenaround-migrate` | `beenaround-backend:0.1.0` | Apply migrations and initialize reference catalogs | `no` |
| `beenaround-api` | `beenaround-backend:0.1.0` | Serve the REST API | `unless-stopped` |
| `beenaround-web` | `beenaround-web:0.1.0` | Serve Flutter Web and proxy API requests | `unless-stopped` |

The Compose project is named `beenaround`. All three services join its bridge network. Only the Web service publishes a host port; the API exposes port 8000 within the Docker network.

```text
Browser / native client
         |
         v
Host bind address:8080 (default)
         |
         v
beenaround-web :80
         | /api/*
         v
beenaround-api :8000
         |
         v
/data/beenaround.db

beenaround-migrate --> same /data directory
                   <-- /catalogs (read-only)
```

Compose starts the API after the migration service completes successfully, and starts the Web service after the API passes its health check. These dependencies govern startup, not continuous supervision or automatic recovery of downstream services.

### Repository layout

```text
BeenAround/
├── compose.yaml
├── .env.example
├── backend/
│   ├── Dockerfile
│   ├── .dockerignore
│   ├── alembic.ini
│   ├── app/
│   ├── migrations/
│   └── scripts/
├── frontend/
│   ├── Dockerfile
│   ├── .dockerignore
│   └── nginx.conf
└── data/                         # operator-managed, ignored by Git
    ├── beenaround.db              # created during initialization
    └── catalogs/
        ├── airports.json.zip
        └── airlines.json.zip
```

## First installation

Run the following commands from the repository root unless indicated otherwise. Obtain the source checkout through the project's distribution channel; access to a public repository or registry is not a prerequisite for private deployment.

### 1. Configure the instance

```bash
cp .env.example .env
chmod 600 .env
openssl rand -hex 32
```

Set `BEENAROUND_SECRET_KEY` in `.env` to the generated value. Keep it private and retain it across ordinary restarts and updates. Do not overwrite an existing environment file when updating an installation.

The example configuration defaults to production and an illustrative HTTPS origin. Replace the public URL and CSRF allowed origins with the actual installation origin.

For an initial local HTTP installation, use:

```dotenv
BEENAROUND_ENVIRONMENT=development
BEENAROUND_PUBLIC_URL=http://localhost:8080
BEENAROUND_CSRF_ALLOWED_ORIGINS=["http://localhost:8080"]
BEENAROUND_BIND_ADDRESS=127.0.0.1
BEENAROUND_WEB_PORT=8080
```

This example is for local testing, not Internet exposure. Use the same hostname and port in the browser as in the configured origin. For production, configure HTTPS and the actual allowed origin as described in [Configuration](configuration.md).

### 2. Prepare persistent storage

For the default Linux host paths:

```bash
mkdir -p data/catalogs
sudo chown 10001:10001 data
sudo chmod 700 data
```

The backend runs as UID/GID 10001. The mounted directory and any existing database must permit that identity to write the database and its journal files. Adapt ownership commands to the host platform and any custom data directory. Do not use world-writable permissions as a workaround.

Place the aviation snapshots in `data/catalogs/` and ensure they and their directory are readable by the backend identity. The catalog mount is read-only inside the migration container. Do not copy a personal database merely to obtain shared aviation reference data.

### 3. Build and start

```bash
docker compose build
docker compose up -d --no-build --pull never
docker compose ps -a
```

The build creates the two local images. The migration service uses the same backend image as the API. The startup command uses those locally built images rather than pulling application images from a registry.

Inspect initialization:

```bash
docker compose logs beenaround-migrate
docker compose logs beenaround-api
```

A successful migration container normally exits with code 0; it is not intended to remain running. A failed initialization must be resolved before proceeding with a fresh installation.

### 4. Complete setup

Open `http://localhost:8080` for the local configuration above. Complete the first-run administrator setup through the application. An existing initialized database should retain its accounts and should not be treated as a fresh installation.

Check the public API route:

```bash
curl --fail http://localhost:8080/api/v1/health
```

Expected response:

```json
{"status":"healthy"}
```

Verify login, a representative travel record write and read, map rendering and persistence after container recreation. Test native clients separately against a reachable server origin.

## Database migrations

The migration service executes:

```sh
alembic upgrade head &&
exec python -m scripts.initialize_catalogs --aviation-catalog-dir /catalogs
```

Catalog initialization only starts after Alembic succeeds. The FastAPI lifespan records startup timestamps; it does not migrate the database or initialize catalogs.

Both backend services receive `BEENAROUND_DATABASE_URL=sqlite:////data/beenaround.db` through Compose. This explicit environment setting overrides the value in the service environment file. Alembic reads the application settings and uses the same database engine configuration.

Normal SQLite connections enable foreign key enforcement and set a 5000 ms busy timeout. Online SQLite migrations temporarily disable foreign key enforcement for table recreation, check for foreign key violations after migration and restore enforcement in the cleanup path. A failed migration is not a guarantee that every schema change has been rolled back.

For an existing installation, stop application writes and make a consistent backup before applying schema changes. Compose startup dependencies do not by themselves prevent an already running API from writing during an update. See [Updating](updating.md) for the upgrade procedure. Do not run independent migration services concurrently against the same database.

## Reference catalogs

Reference catalogs are shared data, separate from user-owned travel records.

| Catalog | Source | Startup behavior |
| --- | --- | --- |
| Countries | Alembic seed migrations | Initializer requires at least one country |
| Cities | Packaged `app/data/cities1000.csv.zip` | Import only if empty |
| Airports | `/catalogs/airports.json.zip` | Import only if empty |
| Airlines | `/catalogs/airlines.json.zip` | Import only if empty |

The city resource is included in the backend package. Aviation snapshots are supplied separately and are not embedded in the image. The default host catalog directory is `./data/catalogs`; `BEENAROUND_CATALOG_DIR` can override it.

### Provisioning aviation snapshots

The expected ZIP members are `airports.json` and `airlines.json` respectively. Each contains a nonempty JSON array of normalized records matching the corresponding database model. Raw upstream CSV files are not interchangeable with these snapshots.

An operator with an existing compatible, populated BeenAround database can generate snapshots using the backend development environment:

```bash
python -m scripts.aviation.export_catalogs \
  --database data/beenaround.db \
  --output-dir data/catalogs
```

Run this command from `backend/`, adjusting the database path as necessary. Transfer the resulting two ZIP files to the deployment's catalog directory.

The exporter opens the source database read-only, reads both catalogs in one transaction, selects explicit shared reference fields in ID order and writes compressed JSON through temporary files. It does not export personal records, credentials or instance settings. Each output file is replaced separately; the pair is not an atomic publication unit.

A new operator without a populated database needs compatible snapshots from an authorized source or a separately prepared reference database. The current source-based installation does not download aviation data automatically. Public snapshot distribution and its licensing review remain separate release work.

### Initialization and failure recovery

The initializer checks countries first, then processes cities, airports and airlines in that order. Each of the latter three catalogs has its own transaction and obtains a SQLite write reservation with `BEGIN IMMEDIATE` before checking whether the table is empty.

The aviation importers skip populated tables before opening the snapshot files. Empty tables require the corresponding valid archive. Records are checked for expected fields, positive integer IDs, duplicate IDs, required values and text constraints. Airport validation also covers coordinate pairs, finite coordinate ranges, scheduled-service booleans and country-code lengths; airline validation checks IATA and ICAO code lengths. Inserts are batched in groups of 1000 and preserve source IDs. Database constraints provide additional integrity enforcement.

The city importer checks the CSV schema, validates rows, rejects duplicate IDs and rejects an empty dataset. In initialization mode it does not refresh existing cities.

If a catalog fails, its transaction rolls back. Earlier successfully initialized catalogs remain committed. Correct the missing or invalid input and rerun initialization through Compose; populated catalogs are skipped. The initializer prints a JSON report after successful completion, including `available`, `initialized` or `skipped` statuses and insertion counts where applicable.

A populated catalog is not necessarily a complete catalog. Initialization does not repair partial datasets, refresh existing records or synchronize upstream changes. Do not delete reference records to force a refresh: personal records may depend on their identifiers.

## Persistent storage

| Host path (default) | Container path | Services | Access |
| --- | --- | --- | --- |
| `./data` | `/data` | Migration, API | Read/write |
| `./data/catalogs` | `/catalogs` | Migration | Read-only |

`BEENAROUND_DATA_DIR` changes the host data directory. The catalog path is configured independently. Both backend services use the same persistent database directory. The Web service does not mount personal data.

Keep the entire SQLite directory on persistent storage, not just the main database file. Journal files may be required for consistency. The connection configuration does not explicitly select WAL mode.

Container recreation and ordinary `docker compose down` do not delete the host bind mount. Deleting the host data directory does. Keep consistent backups and protect them as sensitive data. See [Backup and Restore](backup-restore.md).

## Image builds and runtime security

The backend Dockerfile uses `python:3.12-slim` in both stages. The builder installs the application and runtime dependencies into `/opt/venv`; the runtime copies that environment, Alembic configuration, migrations and scripts. It runs as the non-root `beenaround` user (UID/GID 10001), with one Uvicorn worker listening on `0.0.0.0:8000` and proxy-header interpretation disabled.

The frontend builder uses `debian:bookworm-slim`, checks out Flutter 3.44.8 by default, disables analytics, precaches Web tooling and enforces `pubspec.lock`. The release build uses `--no-pub` and `--no-web-resources-cdn`. The `nginx:stable-alpine` runtime contains the compiled Web assets and the project Nginx configuration.

All services set `no-new-privileges:true`. The backend services drop all Linux capabilities. The Web Dockerfile does not declare a non-root runtime user or an equivalent capability policy.

Build contexts exclude local environment files, private keys, development artifacts and generated caches. The backend additionally excludes runtime data, databases, logs and backups; the frontend excludes native platform directories and signing keys. Root runtime data and environment secrets are ignored by Git. Keep secrets outside build inputs regardless of these exclusions.

Image tags and Flutter version identify the current build configuration, but base images are not pinned by digest and Python dependencies are not fully locked. Rebuilding the same source revision is not guaranteed to produce identical images.

## Networking and Web serving

Nginx listens on container port 80. Compose publishes it at `127.0.0.1:8080` by default, configurable through `BEENAROUND_BIND_ADDRESS` and `BEENAROUND_WEB_PORT`.

| Request | Handling |
| --- | --- |
| `/api/*` | Proxy to `http://beenaround-api:8000`, preserving the request path |
| Existing static assets | Serve from `/usr/share/nginx/html` |
| Other application routes | Fall back to `/index.html` |

Flutter Web release builds derive their API base URL from the browser origin, using `/api/v1/`. `BEENAROUND_API_URL` is a compile-time override used only in debug Web builds. Native clients use a configured HTTP or HTTPS origin, not an API endpoint or arbitrary path.

Nginx sets `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` and `Referrer-Policy: same-origin`, and disables server version tokens. The entry point, version metadata, bootstrap script, service worker and main JavaScript use `expires -1` to require cache revalidation.

The maximum request body is `20m`, matching the backend personal import limit of 20 MiB. Proxy connection timeout is 10 seconds; send and read timeouts are 60 seconds. Long-running imports can encounter the proxy read timeout before the client's two-minute timeout. A timeout does not prove that a write failed to commit.

### Remote access and HTTPS

The bundled Nginx configuration does not terminate TLS. For production remote access, place an appropriately configured HTTPS reverse proxy in front of the Web service and set the public URL and CSRF origins to match the external origin. Keep the API unpublished. A host-based proxy can use the loopback binding; other proxy topologies may need a different reachable binding or network configuration.

Do not expose the default development HTTP configuration to the Internet. Native devices cannot use the server's loopback address to reach it remotely. Validate routing, certificate trust, browser cookies, CSRF and authentication for the chosen topology. The API does not trust forwarded proxy headers through Uvicorn's proxy-header handling.

## Health checks and routine operation

The API health check uses Python's `urllib.request` against `http://127.0.0.1:8000/api/v1/health` inside the container. It runs every 30 seconds with a 10-second Docker timeout, three retries and a 15-second start period; the HTTP request itself has a five-second timeout.

The endpoint returns a static healthy response. It does not check database writability, migration revision, catalog completeness or authentication. There is no separate Web health check in the Compose manifest.

From the repository root:

```bash
docker compose ps -a
docker compose logs -f
docker compose logs --tail=100 beenaround-migrate
docker compose down
docker compose up -d --no-build --pull never
```

Use `down` for an intentional stop of the stack, not as a diagnostic command while users are working. Preserve the environment file and data directory. Avoid `down -v` as a routine operational habit, particularly if additional named volumes are introduced later.

## Validation and current limits

M10 validated source builds on ARM64 and AMD64, fresh initialization, repeated catalog initialization, preservation of existing catalogs, persistent storage permissions, an existing database migration rehearsal and a private AMD64 server deployment. The first private deployment used source revision `a290085`.

The current deployment remains a private, manually operated installation model. A full invalid-snapshot recovery matrix, complete rollback rehearsal, Git-based update rehearsal, native deployment validation and public security review remain outstanding. Dedicated automated tests for the catalog initialization and snapshot utilities were not identified in the current test search.

Operational improvements include stronger build reproducibility, explicit container log rotation, more comprehensive readiness checks, Web runtime hardening and validation of large imports through the proxy. The current health check and container security settings should not be interpreted as a complete production security audit.
