# Getting Started

This guide sets up BeenAround for local development without Docker. Run FastAPI and Flutter in separate terminals. For a containerized installation, follow [Docker deployment](../deployment/docker.md) instead.

## Requirements

| Tool | Requirement or purpose |
| --- | --- |
| Git | Obtain and manage the source |
| Python | 3.12 or later, as declared in `backend/pyproject.toml` |
| Flutter | SDK compatible with Dart `^3.12.2` |
| Chrome | Flutter Web development |
| Xcode on macOS | iOS simulator and device builds |
| Android SDK | Android emulator and device builds |

The development environment uses Python 3.12.8 and Flutter 3.44.8 (Dart 3.12.2). The Docker Web build also uses Flutter 3.44.8. These are reference versions, not additional minimum requirements.

```bash
python3 --version
flutter --version
flutter doctor
```

Resolve toolchain issues for the platforms you intend to use.

## Obtain the source

```bash
git clone https://github.com/souocare/BeenAround.git
cd BeenAround
```

Access to the repository is required. Public release preparation is still pending.

The repository contains `backend/` (API, migrations, scripts and tests), `frontend/` (Flutter application, assets and tests), `docs/` and the root Docker Compose configuration. See the [backend](../architecture/backend.md) and [frontend](../architecture/frontend.md) architecture guides for the internal layout.

## Backend environment

From `backend/`, on macOS or Linux:

```bash
python3.12 -m venv .beenaroundvenv
source .beenaroundvenv/bin/activate
python -m pip install -e '.[dev]'
```

On Windows, use the activation script appropriate to your shell. The development extra includes pytest, pytest-cov, Ruff and reference-data tooling. Reuse an existing compatible virtual environment if available.

## Local configuration

The backend reads `.env` from the repository root, regardless of the current working directory. Settings use the `BEENAROUND_` prefix. The root `.env.example` targets Docker and production; its container database path is not suitable for a native development process.

Generate a development secret:

```bash
python -c 'import secrets; print(secrets.token_urlsafe(48))'
```

For a fresh local checkout, create `.env` in the repository root with the following values. Replace the secret placeholder with the generated value. If a configuration already exists, preserve it and review the database target before making changes.

```dotenv
BEENAROUND_ENVIRONMENT=development
BEENAROUND_DEBUG=false
BEENAROUND_LOG_LEVEL=info
BEENAROUND_SECRET_KEY=REPLACE_WITH_GENERATED_SECRET
BEENAROUND_DATABASE_URL=sqlite:///data/beenaround-dev.db
BEENAROUND_PUBLIC_URL=http://localhost:3000
BEENAROUND_CSRF_ALLOWED_ORIGINS=["http://localhost:3000"]
BEENAROUND_CORS_ALLOWED_ORIGINS=["http://localhost:3000"]
```

This example assumes all backend commands run from `backend/`. The relative database path resolves to `backend/data/beenaround-dev.db`; the engine creates its parent directory when necessary. Without a database override, the default is `backend/data/beenaround.db` using an absolute path. An absolute development database URL is preferable if commands are launched from different directories.

Keep the same secret across restarts. Never commit `.env`, credentials or runtime databases. Environment variables can override file settings; check for conflicting shell exports before running migrations. Do not reuse this HTTP configuration for production. See [Configuration](../deployment/configuration.md).

## Database and reference catalogs

From `backend/`, with the virtual environment active:

```bash
alembic upgrade head
alembic current
```

Alembic uses `migrations/env.py` and the application's configured database URL. Migrations populate the country catalog. API startup does not apply migrations or initialize the remaining catalogs. Back up existing databases before migrating; do not replace Alembic with `create_all()`.

### Initialize all catalogs

The country data and compressed city catalog (`app/data/cities1000.csv.zip`) are tracked in the repository. Airport and airline snapshots must be provisioned separately. Place the normalized archives in `backend/data/catalogs/`:

| Archive | Required ZIP member |
| --- | --- |
| `airports.json.zip` | `airports.json` |
| `airlines.json.zip` | `airlines.json` |

These are BeenAround-format snapshots, not arbitrary upstream ZIP downloads. Obtain compatible snapshots before initializing an empty aviation catalog. The current public distribution procedure for these files is not established.

```bash
python -m scripts.initialize_catalogs
```

The initializer checks that countries exist, imports cities if empty, then initializes airports and airlines independently if empty. Existing nonempty catalogs are skipped, not updated. The command prints a JSON report. Use `--aviation-catalog-dir` to select another snapshot directory, or set `BEENAROUND_AVIATION_CATALOG_DIR` in the process environment.

### Develop without aviation snapshots

The full initializer does **not** silently skip missing archives when the corresponding aviation table is empty. It fails when opening the missing ZIP. Earlier catalog imports may already have committed.

For geography-only development, initialize the bundled city catalog directly using the same function as the full initializer:

```bash
python - <<'PY'
from importlib.resources import as_file, files
from app.core.config import get_settings
from app.db.session import create_database_engine
from scripts.geography.import_cities import import_cities

engine = create_database_engine(get_settings().database_url)
try:
    with as_file(files('app.data').joinpath('cities1000.csv.zip')) as path:
        print(import_cities(engine=engine, catalog_path=path, only_if_empty=True))
finally:
    engine.dispose()
PY
```

This is a development workaround, not a separate supported initializer command. Airport and airline catalogs remain empty on a fresh database, so aviation workflows cannot be fully exercised. Run the full initializer once compatible snapshots are available. See [Geography data](../GEOGRAPHY_DATA.md) for reference-data context.

## Start the API

From `backend/`:

```bash
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000
```

Check connectivity:

```bash
curl http://localhost:8000/api/v1/health
```

A successful health response confirms API connectivity, not catalog completeness or authentication readiness. Interactive API documentation is available at `http://localhost:8000/docs`.

## Start Flutter

From `frontend/`:

```bash
flutter pub get
flutter devices
```

The native city catalog (`assets/geo/cities_catalog.sqlite`) is tracked in Git despite the general SQLite ignore rules. Do not regenerate it simply to start development. The application also uses bundled geographic, branding and legal assets. Web loads MapLibre JavaScript and CSS from `web/vendor/maplibre/`; ensure these files are present in the checkout.

### Web

```bash
flutter run -d chrome \
  --web-hostname localhost \
  --web-port 3000 \
  --dart-define=BEENAROUND_API_URL=http://localhost:8000
```

The debug-only override supplies the server origin; `ServerConfig` appends `/api/v1/`. Use `localhost` consistently for both browser and API. Different ports are different origins, so the CORS and CSRF lists must include the exact frontend origin. Browser authentication uses cookies and credentialed requests. Restart the backend after changing settings.

Release Web builds ignore this override and use the browser's own origin. Use the Docker/Nginx setup to exercise the deployed same-origin configuration rather than serving a release build on an unrelated port.

### iOS and Android

```bash
flutter run -d <device-id>
```

Replace `<device-id>` with a target from `flutter devices`. On first launch, enter the server origin in the app, without `/api/v1/` or another path. The app saves the server configuration locally.

| Target | Typical host address for local development |
| --- | --- |
| iOS simulator | `http://localhost:8000` |
| Standard Android emulator | `http://10.0.2.2:8000` |
| Physical device | Host computer's reachable LAN address or trusted HTTPS origin |

These addresses describe routing, not guaranteed HTTP permission. The inspected iOS configuration contains no explicit ATS exception; Android declares Internet permission but no explicit cleartext exception in the inspected manifests. Platform policies may reject HTTP. Prefer a reachable HTTPS endpoint with a trusted certificate. Do not weaken release network security to enable local testing.

For LAN testing, bind the API to a reachable interface (for example `--host 0.0.0.0` instead of `127.0.0.1`), restrict access using the host firewall and use only a trusted development network. Do not expose the development server publicly. Mobile authentication uses bearer tokens rather than browser session cookies.

## First-run administrator

With an empty user table, application bootstrap presents the initial administrator setup after connectivity checks. Create a test administrator with a password of at least 12 characters, then sign in separately. Setup does not automatically authenticate the new account. Existing installations proceed to authentication instead.

Use synthetic travel records and test credentials. Never include real passwords, tokens or personal travel exports in screenshots or issue reports.

## Quality checks

From `backend/`:

```bash
ruff format --check .
ruff check .
python -m pytest -q
```

From `frontend/`:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

To apply formatting, use `ruff format .` or `dart format lib test` in the respective directory. Review the changes before committing. From the repository root:

```bash
git diff --check
git status --short
git diff --stat
```

See [Testing](testing.md) for the broader validation strategy. Automated tests do not replace device and browser checks for native plugins, maps, networking and authentication.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Python imports fail | Active environment, editable installation and working directory |
| Database path is unexpected | Root `.env`, shell overrides and relative SQLite path |
| Missing tables | Migration target and `alembic current` |
| Catalog initialization fails | Country migrations, snapshot paths, archive members and record validity |
| Airport search is empty | Aviation catalog provisioning |
| Web cannot connect | Debug API override, host, port and CORS configuration |
| Web login or writes fail | Consistent hostname, cookie behavior and trusted CSRF origin |
| Mobile cannot connect | Routing, bind address, firewall, TLS trust and platform HTTP policy |
| Map or city assets fail to load | Bundled assets, Web vendor files and Flutter build output |
| SQLite reports a lock | Concurrent writers and transaction duration |

Do not disable CSRF, foreign-key enforcement or ownership checks to bypass development errors.

## Related documentation

- [Architecture overview](../architecture/overview.md)
- [Authentication](../features/authentication.md)
- [Database architecture](../architecture/database.md)
- [Development conventions](conventions.md)
- [Testing](testing.md)
- [Contributing](contributing.md)
- [Docker deployment](../deployment/docker.md)
