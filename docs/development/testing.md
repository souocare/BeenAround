# Testing and quality assurance

BeenAround stores personal travel history. Tests should protect the meaning of that history, prevent unintended changes and associations, enforce user isolation, and verify that statistics reflect their documented definitions.

This guide describes the existing test infrastructure and the checks expected for future changes. A passing automated suite is not evidence that every device, deployment or security scenario has been validated.

## Local checks

Use separate terminals in `backend/` and `frontend/`. Follow [Getting Started](getting-started.md) to install dependencies.

### Backend

Activate the development virtual environment and run:

```bash
source .beenaroundvenv/bin/activate
ruff format --check .
ruff check .
python -m pytest -q
```

Run focused tests while developing, for example:

```bash
python -m pytest -q tests/test_residence_concurrency.py
python -m pytest -q tests/test_account_api.py -k personal_import
python -m pytest -q tests/test_migrations.py
```

The pytest configuration in `pyproject.toml` selects `tests/`, adds the backend directory to the Python path and uses importlib import mode. Use `python -m pytest` to select the active interpreter. `ruff format` modifies files; `ruff format --check` does not.

### Frontend

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Focused examples:

```bash
flutter test test/features/map/
flutter test test/features/trips/
flutter test test/features/account/application/personal_import_cubit_test.dart
```

Use `dart format lib test` to apply formatting. The analyzer includes `flutter_lints/flutter.yaml` through `analysis_options.yaml`.

### Review the change

From the repository root:

```bash
git diff --check
git status --short
git diff --stat
git diff
```

Look for weakened assertions, accidental test skips, unrelated changes, credentials, generated databases and logs. Documentation-only changes need link, command and formatting checks, not necessarily a full application build.

## Test organization

| Location | Scope |
| --- | --- |
| `backend/tests/` | API, services, schemas, models, repositories, migrations, concurrency and runtime checks |
| `backend/tests/domain/` | Flight rules and geographic distance |
| `backend/tests/aviation/` | Airport time zones and aviation imports |
| `backend/tests/geography/` | Country mapping, city preparation and import |
| `frontend/test/app/` | Bootstrap, shell, theme and shared widgets |
| `frontend/test/core/` | Configuration, networking, formatting, models and shared widgets |
| `frontend/test/features/` | Feature models, repositories, Cubits and presentation |

Backend fixtures are defined locally in test modules; there is no shared `tests/conftest.py` in the current tree. Flutter uses feature-specific fixtures, fake repositories and helpers, including those under administration, authentication, residences, trips and wishlist. Reuse suitable helpers before introducing new test infrastructure.

No dedicated Flutter `integration_test/` suite or automated CI configuration has been identified. Tests with integration in their filename under `test/` do not establish device-level integration coverage.

## Backend test infrastructure

### Isolated databases and API clients

`tests/test_auth_api.py` illustrates the API fixture pattern:

- Create a file-backed SQLite database under pytest's `tmp_path` using `create_database_engine`.
- Create the schema with `Base.metadata.create_all(engine)` and seed synthetic users.
- Construct explicit `Settings` with `_env_file=None`, a test secret and a trusted test origin.
- Create the FastAPI application with `create_app(settings=settings)` and override `get_db` and `get_settings`.
- Use `TestClient` as a context manager, with a separate SQLAlchemy session for each request.
- Clear dependency overrides and dispose of the engine during teardown.

This is a representative fixture, not a guarantee that every test follows the same lifecycle. Prefer reliable teardown even on failure. Never direct tests at an existing personal or deployed database. Explicitly isolate settings and engines, including services that open their own transactions. Overriding a request session alone does not necessarily isolate every database access path.

The application engine enables SQLite foreign keys and sets a busy timeout. `tests/test_database.py` checks foreign-key enforcement, directory creation, persistence across sessions and rejection of invalid references.

Use metadata-created schemas for focused tests where migration history is irrelevant. They do not replace Alembic tests or reproduce every migration-created database object.

### Domain, schema and persistence tests

Prefer pure unit tests for deterministic rules. Parameterize boundary cases, including leap years, partial dates, interval ordering and daylight-saving transitions. Test schema validation separately from persistence constraints. Verify omitted PATCH fields versus explicit null values, uniqueness, foreign keys, cascade behavior and preservation of historical data.

Repository tests should exercise the queries and constraints on which services depend. Service tests should verify business decisions and transaction outcomes, not merely that a repository method was called.

### HTTP contracts

Exercise the FastAPI application through `TestClient` for request validation, authentication, authorization, status codes, response bodies and database effects. Use the actual versioned routes and schemas. A healthy `/api/v1/health` response is a liveness check, not proof of catalog or database readiness.

Do not override away the authorization or transaction mechanism that a test is intended to exercise. Check both the response and persisted state for mutations, including rejected requests.

## Transactions and concurrency

`sqlite_write_session(engine)` reserves the writer lock with `BEGIN IMMEDIATE` before application queries, flushes and commits on success, and rolls back on exceptions. Tests of read-dependent writes must exercise this behavior with independent connections to a file-backed database.

The residence concurrency suite holds a transaction open while a competing writer runs in a `ThreadPoolExecutor`. It checks that the competing operation cannot finish during the first transaction and must recheck overlaps after commit. The suite also includes stale-confirmation tests. Prefer controlled synchronization and bounded waits; avoid arbitrary sleeps as proof of correctness.

Existing concurrency modules cover residences, visits, wishlist entries, registration, user creation, instance settings, account updates and deletion, password changes and session management. Read-transaction tests are also present. The following requirements apply when extending those areas:

- Recheck business constraints after acquiring the write reservation.
- Reject stale confirmations without applying unintended changes.
- Preserve uniqueness and idempotency under competing writes.
- Roll back failed atomic operations and verify final persisted state.
- Check ownership and authorization when a concurrent change can invalidate them.

A filename inventory does not establish exhaustive coverage of every interleaving. Add targeted regressions when a new race is discovered.

## Migrations and reference data

`tests/test_migrations.py` uses temporary database paths, `monkeypatch` for `BEENAROUND_DATABASE_URL`, Alembic configuration pointing to `migrations/`, and `get_settings.cache_clear()` around migration execution. It includes an upgrade to head and a historical upgrade that preserves visit dates while adding date precision.

Dedicated modules also cover airport FTS migration, country counting, instance settings, portable identities and schema filters. For new revisions, test a fresh upgrade and relevant existing-data upgrades, including constraints, indexes, data transformations and foreign-key integrity. Test downgrade behavior where supported; document any irreversible loss of semantics.

Catalog tests cover city import idempotency and rollback, airport and airline imports, stable airline IDs, airport time zones and FTS synchronization. These importer tests do not by themselves validate the complete deployment snapshot initialization workflow. Add smoke tests for empty catalogs, missing snapshots, repeated initialization and existing databases before public distribution.

Keep routine fixtures small and deterministic. Use synthetic records, known time zones and representative catalog entries. Avoid live map services and changing external APIs in routine tests.

## Authentication, authorization and privacy

Use distinct users and records to test ownership boundaries. A valid session must not grant access to another user's history, nested associations or aggregates.

| Area | Regression requirements |
| --- | --- |
| Setup and registration | First administrator, registration policy, duplicate identities and competing requests |
| Authentication | Invalid credentials, password verification, safe responses and session creation |
| Web sessions | Cookie attributes, CSRF, trusted origins and logout |
| Mobile sessions | Bearer validation, refresh rotation, expiry and revocation |
| Administration | Current administrator authorization, last-active-admin protection and user actions |
| Account | Password changes, session invalidation, deletion and cross-owner integrity |
| Private records | Read, update, delete, association and aggregate isolation |
| Client networking | Credential scope, refresh/retry behavior and obsolete session responses |

Existing API, session, CSRF, administration and concurrency modules provide the foundation for these checks. Extend tests for sensitive validation errors, caching and other security controls as they are implemented. Do not treat configured but unimplemented login rate limits as a tested protection.

See [Authentication Architecture](../architecture/authentication.md) and [Security](../architecture/security.md).

## Personal data portability

Backend export and import API tests live in `tests/test_account_api.py`; parser tests live in `tests/test_personal_import_parser.py`. Portable identity migration tests are separate.

The existing named API cases include authentication, empty and complete exports, mobile export, current-user preferences, portable identities and rejection of cross-user associations. Import cases include native exports, invalid documents, catalog resolution across differing IDs, incompatible identities, new and unchanged history, portable identity conflicts, natural wishlist identity, cross-account restoration, stale previews, rollback, residence overlap and authentication/CSRF.

Protect the following contracts when changing portability:

- Exports contain only the current user's portable history and permitted preferences, with no credentials or session data.
- References resolve consistently against destination catalogs; imported identities remain stable without reusing another account's internal IDs.
- Preview does not persist changes. Confirmation revalidates the plan against current state and applies it atomically.
- Repeated equivalent imports do not duplicate records or associations. Conflicts do not silently overwrite history.
- Preference import remains optional and respects the documented merge rules.

Flutter has export/import Cubit and API repository tests. File selection, native sharing, browser downloads, large documents and uncertain network outcomes also require platform-level checks. See [Personal Data Export](../features/personal-data-export.md) and [Personal Data Import](../features/personal-data-import.md).

## Flutter tests

### Models, repositories and Cubits

Test parsers, serializers, formatters and deterministic domain calculations without rendering widgets. Repository tests should check request paths, payloads, response parsing and error mapping using controlled responses.

Use fake repositories and controlled futures for Cubit tests. Cover loading, success, empty and failure states, retry, retained data during refresh, obsolete responses and session changes. Test partial success explicitly: a saved visit or Trip may remain valid even if a subsequent association fails. Confirmation flows must not mutate data before approval.

Bootstrap and authentication tests should cover overlapping requests and session invalidation, not just sequential success. Test the authentication interceptor's credential boundaries and bounded retry behavior.

### Widgets, navigation and accessibility

Assert visible behavior: validation messages, dialogs, loading and error feedback, search results, action menus and navigation callbacks. Cover adaptive layouts around the app shell's 800-logical-pixel breakpoint and feature-specific breakpoints where applicable. Test dark and light appearance where a change affects contrast or readability.

Administration includes explicit contrast and semantics tests. Extend accessibility checks to other affected screens rather than assuming application-wide coverage.

An unresolved future may keep an indeterminate progress indicator active indefinitely. Complete controlled futures and use bounded `pump()` calls before `pumpAndSettle()` when needed. Avoid masking asynchronous defects with longer arbitrary timeouts.

## Feature regression matrix

The matrix lists behavior to protect, not a claim that every case is already automated.

| Feature | Required regression focus |
| --- | --- |
| Explore and countries | Independent Been/Lived/Wish states, multiple visits, date precision, no inferred transit visits |
| Cities | Catalog identity, explicit parent links, confirmed date expansion |
| Residences | Overlap classification, stale confirmation, no automatic visits |
| Flights | Catalog search, local time and duration, planned/flown distinction, PATCH clearing |
| Trips and associations | Explicit many-to-many links, suggestions, ownership, idempotency, unlinking and partial success |
| Wishlist | Independent destinations, optional parent-country entry, duplicate prevention |
| Map | Projections, filters, route geometry, search, selection and camera behavior |
| Statistics | Metric definitions, distinct counts, partial dates, user isolation and planned-flight exclusion where required |
| Profile and preferences | Identity synchronization, appearance, counting settings and session-scoped state |
| Administration and account | Permissions, user lifecycle, deletion integrity and session invalidation |
| Portability | Reference resolution, stable identities, preview conflicts and atomic confirmation |

Map tests cover projections, geometry, search, panels, visibility and selection independently of the native renderer. Statistics fixtures should distinguish repeated visits, residences without visits, partially dated records, shared Trip associations and missing distance estimates. Do not apply a single definition of visited to all metrics. Follow [Statistics](../features/statistics.md) and [Map](../features/map.md).

## Platform and deployment validation

A passing Flutter unit/widget suite cannot establish native plugin behavior or browser networking. Before release, exercise relevant flows on Web, iOS and Android using a disposable server and synthetic accounts.

| Area | Manual or integration checks |
| --- | --- |
| Authentication | First run, login, restart, expiry, logout and account switching |
| Networking | Web same-origin deployment, development CORS/CSRF, mobile HTTPS and unreachable servers |
| MapLibre | Style initialization/reload, hit testing, camera movement, overlays and dense-map performance |
| Native storage | Secure token persistence, invalidation and server changes |
| Portability | File picker, share sheet, browser download, cancellation and import confirmation |
| Responsive UI | Narrow/wide layouts, rotation, keyboard and accessibility |
| Docker | Fresh build, migration service completion, API health, Web proxy and persistence after restart |
| Recovery | Backup, restore, upgrade and rollback rehearsal on disposable data |

For deployment checks, follow [Docker Deployment](../deployment/docker.md) and [Backup and Restore](../deployment/backup-restore.md). Provision required aviation snapshots for a fresh Compose installation; missing snapshots currently prevent initialization of empty aviation catalogs. Do not use a live instance for destructive smoke tests.

## Coverage and CI

The project includes pytest-cov as a development dependency. Optional local coverage commands are:

```bash
# Backend
python -m pytest --cov=app --cov-report=term-missing
```

```bash
# Frontend
flutter test --coverage
```

Flutter writes LCOV data to `coverage/lcov.info`. Coverage identifies unexercised code, not correctness. No measured baseline or mandatory percentage is established here. Document exclusions and measurement scope before comparing results.

The following CI gates are proposed for M11, not currently enforced by a committed workflow:

| Gate | Command |
| --- | --- |
| Backend formatting | `ruff format --check .` |
| Backend lint | `ruff check .` |
| Backend tests | `python -m pytest -q` |
| Frontend formatting | `dart format --output=none --set-exit-if-changed lib test` |
| Frontend analysis | `flutter analyze` |
| Frontend tests | `flutter test` |
| Web release build | `flutter build web --release` |
| Docker build | `docker compose build` (repository root) |

Use disposable data, explicit test settings and compatible toolchains. Add migration and deployment smoke tests as the release workflow matures. A successful build alone does not establish runtime readiness. Do not impose a coverage threshold before measuring the baseline and reviewing critical gaps.

## Ready for review

Before submitting a behavior change, verify the intended domain rules, successful and rejected operations, ownership boundaries, persistence effects and relevant UI states. Run focused checks followed by the applicable broader suites. Identify platform behavior that remains untested and update documentation alongside the implementation.

Investigate failures by reproducing the smallest failing case and checking fixtures, code and migrations. Add a regression test for defects. Do not weaken assertions or skip failures merely to obtain a passing suite.

## Related documentation

- [Getting Started](getting-started.md)
- [Development Conventions](conventions.md)
- [Contributing](contributing.md)
- [Backend Architecture](../architecture/backend.md)
- [Frontend Architecture](../architecture/frontend.md)
- [Database Architecture](../architecture/database.md)
- [API Design](../architecture/api-design.md)
- [Feature documentation](../README.md#features)
