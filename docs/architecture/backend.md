# Backend architecture

BeenAround's FastAPI backend manages accounts, personal travel history, shared reference catalogs and derived statistics. It is the authority for access control, data integrity and business rules. Flutter can validate input and guide users through confirmation workflows, but it cannot replace server-side enforcement.

The backend uses a pragmatic layered architecture. HTTP contracts, domain rules and persistence have distinct responsibilities without requiring every operation to pass through an identical sequence of abstractions. Services may use SQLAlchemy directly when a separate repository would add little value.

## Runtime and application lifecycle

The backend requires Python 3.12 or later and uses FastAPI, Pydantic, SQLAlchemy 2, SQLite and Alembic. Database access is synchronous. Uvicorn serves the application; the Docker deployment runs one API worker.

`app/main.py` exposes `create_app(settings: Settings | None = None) -> FastAPI` and a module-level application instance. The factory uses the supplied settings or `get_settings()`, sets the API title, package version and debug mode, stores settings in application state, registers middleware and includes the root router.

The lifespan handler records two startup values:

- `app.state.started_at`: UTC startup timestamp.
- `app.state.started_monotonic`: monotonic clock reference used to calculate uptime without relying on wall-clock adjustments.

`app/core/version.py` defines the API version and prefix separately from the installed backend package version. The current API prefix is `/api/v1`; the backend package version is `0.1.0`. An unavailable package version is reported as `unknown`.

Startup does not apply migrations or import reference catalogs inside the FastAPI process. Those operations belong to deployment initialization.

### Middleware

`CSRFMiddleware` checks the origin of unsafe requests carrying the Web session cookie. Trusted origins come from application settings. `CORSMiddleware` is installed only when a nonempty CORS origin list is configured; it permits credentials and the configured HTTP methods. Production configuration requires an empty CORS list and trusted HTTPS CSRF origins.

CORS and CSRF serve different purposes. Neither establishes the identity of a caller or authorizes access to a personal record.

## Source layout

All paths in this document are relative to `backend/` unless stated otherwise.

| Directory | Responsibility |
| --- | --- |
| `app/api/` | Routes, dependencies and HTTP-specific response handling. |
| `app/schemas/` | Request validation and response contracts. |
| `app/services/` | Application operations, policies, transaction coordination and statistics. |
| `app/domain/` | Reusable business rules, calculations and shared date constraint expressions. |
| `app/repositories/` | Resource queries and persistence operations. |
| `app/models/` | SQLAlchemy entities, indexes and relational constraints. |
| `app/db/` | Engine, sessions, transaction helpers, model registration and diagnostics. |
| `app/core/` | Configuration, versioning, credentials and security utilities. |
| `app/middleware/` | HTTP middleware. |
| `app/data/` | Bundled reference data. |
| `migrations/` | Alembic environment and revision history. |
| `scripts/` | Catalog preparation, imports, exports and deployment initialization. |
| `tests/` | Automated backend tests. |

This layout does not imply strict dependency inversion. Services can depend on ORM models and sessions; some routes coordinate transactions directly. Domain modules are independent of HTTP, although `visit_date_constraints.py` deliberately contains SQLite-compatible SQL expressions shared by persistence models.

## HTTP boundary

`app/api/router.py` registers 17 feature routers under the versioned prefix.

| API area | Modules |
| --- | --- |
| Setup and public instance information | `setup.py`, `instance.py` |
| Authentication and registration | `auth.py` |
| Geography | `countries.py`, `cities.py` |
| Visits | `country_visits.py`, `city_visits.py` |
| Residences and wishlist | `residences.py`, `wishlist_entries.py` |
| Trips and associations | `trips.py`, `trip_associations.py` |
| Aviation catalogs and flights | `airports.py`, `airlines.py`, `flights.py` |
| Statistics | `statistics.py` |
| Account and personal data | `account.py` |
| Administration | `admin.py` |

Additional API modules support registration, personal import, cookie operations and sensitive validation responses. They are not additional independently registered root routers.

The root router also exposes:

```http
GET /api/v1/health
```

```json
{"status": "healthy"}
```

This is a liveness response, not a database or migration readiness check.

Route handlers translate HTTP input into application operations and return explicit response schemas. Business failures should be mapped to appropriate HTTP errors without duplicating domain rules in each endpoint. See [API design](api-design.md) for the public contracts.

### Request dependencies

`app/api/dependencies.py` defines reusable annotated dependencies for database sessions, settings and authenticated identities.

| Dependency | Responsibility |
| --- | --- |
| `DatabaseSession` | Request-scoped SQLAlchemy session. |
| `ApplicationSettings` | Settings resolved through `get_settings`. |
| `CurrentAuthentication`, `CurrentUser` | Web authentication and active user. |
| `CurrentMobileAuthentication`, `CurrentMobileUser` | Native Bearer authentication and active user. |
| `CurrentApiAuthentication` | Unified authentication retaining both user and session. |
| `CurrentApiUser` | Active user authenticated through either transport. |
| `AdminUser`, `AdminApiUser` | Web-only or unified administrator authorization. |

`AuthenticatedUser` contains the user and the resolved authentication session. Operations such as password changes, account deletion and session management need this session context rather than only a user identifier.

### Sensitive requests

`SensitiveRequestRoute` in `app/api/sensitive_route.py` catches request validation errors for routes configured to use it. It returns HTTP 422 with sanitized error types, allowlisted field locations and fixed messages. Raw input and arbitrary validation context are excluded, and the response uses `Cache-Control: no-store`.

`AccountSecurityRoute` allows locations for `current_password` and `new_password`. `RegistrationRoute`, defined in `registration_route.py`, allows `username`, `email`, `display_name` and `password`. Unrecognized locations are reduced to the request body rather than reflected back to the caller.

This is targeted route protection, not a global replacement for FastAPI validation handling. New sensitive endpoints must be reviewed explicitly.

`session_cookies.py` centralizes Web cookie removal, using the API prefix as the cookie path, HttpOnly, SameSite Lax and Secure outside development.

## Services and domain rules

Services coordinate application operations. They resolve referenced records, enforce policies, apply changes and manage the relevant persistence boundary. The code uses both functions and classes; the choice follows the operation's needs rather than a universal service interface.

Reusable domain modules include:

| Module | Responsibility |
| --- | --- |
| `visit_dates.py` | Partial-date normalization, bounds, validation and updates. |
| `visit_date_constraints.py` | Shared SQL expressions for canonical date storage and valid ranges. |
| `city_country_visit_association.py` | Association compatibility and explicit date-expansion confirmation. |
| `trip_dates.py` | Optional Trip date boundaries and updates. |
| `residences.py` | Residence date and destination validation, overlap classification. |
| `flights.py` | Flight status, cabin class and field consistency. |
| `geographic_distance.py` | Great-circle distance calculations. |
| `geographic_milestones.py` | Precision-aware first and latest-new destination selection. |

A rule used by several workflows should have one authoritative implementation. Importing a visit or creating it through a normal API operation must not introduce incompatible date or ownership semantics.

## Persistence boundary

Repositories handle resource-oriented queries and mutations. SQLAlchemy models define the physical relationships and constraints. Pydantic schemas define the HTTP representation independently of the database schema.

Repositories are not the exclusive location for SQL. Statistics services use SQLAlchemy expressions and ORM models directly for joins, aggregates and specialized projections. This avoids forcing analytical queries into unrelated CRUD repositories.

All personal queries must respect the authenticated owner. Foreign keys ensure referenced records exist; they do not prove that two records belong to the same user. Association operations must check ownership of both endpoints.

The database includes separate internal and portable identities for six personal record types. Internal IDs support local relationships; portable IDs support recognition across exports and imports. See [Database architecture](database.md) and [Domain model](domain-model.md).

## Transaction ownership

`app/db/session.py` creates the synchronous engine with `pool_pre_ping=True`. SQLite connections enable foreign keys and set a five-second busy timeout. The engine factory does not explicitly enable WAL mode.

`SessionLocal` uses `autoflush=False` and `expire_on_commit=False`. The `get_db()` dependency yields and closes a session without committing automatically.

### Explicit write transactions

`sqlite_write_session(engine)` in `app/db/write_transactions.py` opens a dedicated SQLite connection and executes `BEGIN IMMEDIATE` before application queries. It binds a session to that connection, flushes and commits on success, and rolls back on failure.

Current call sites include Trip mutations, Trip associations, flight mutations, wishlist mutations, country-visit updates, city-visit creation and updates, and personal import execution.

This strategy reserves the writer lock before checking state. It protects cooperating read-before-write operations, but does not remove SQLite's single-writer limit or replace relational constraints.

### Request-session transactions

Other operations manage transactions directly on their supplied sessions. Examples include authentication sessions, setup, registration, account updates and deletion, password changes, preferences, continent assignments, administrator mutations and instance settings.

Some repositories also contain commit paths, including country visits, city visits, residences and wishlist entries. Their presence does not mean every invocation commits independently. Callers must inspect the repository contract before composing several writes into one atomic operation.

Sensitive account and administration operations use their own concurrency safeguards, including conditional writes and revalidation of current state. The explicit write-session helper is not the only concurrency mechanism in the backend.

A multi-record operation must have one transaction owner. Avoid intermediate commits, unrelated sessions and assumptions that a sequence of HTTP requests forms one database transaction.

### Consistent read transactions

`sqlite_read_session(engine)` in `app/db/read_transactions.py` executes an explicit `BEGIN` on a dedicated connection. This provides a consistent snapshot across subsequent queries, including with SQLite legacy transaction control. The helper does not reserve the writer lock and rolls back when the context exits; it never commits changes.

Personal export and import preview use this helper. Import execution instead obtains a write reservation and rebuilds the import plan against current state.

The existence of this helper does not imply that every multi-query statistics response uses an explicit snapshot transaction.

## Authentication and authorization

Authentication is implemented across `api/auth.py`, `api/dependencies.py`, `services/authentication.py`, `services/auth_sessions.py`, session repositories and the security utilities under `core/`.

Web authentication resolves a persistent session using the cookie credential and verifies the session type and active user. Native authentication validates a signed access token and checks its associated persistent session, including user identity, session type, revocation and expiry.

For unified API authentication, an explicitly supplied Authorization header takes precedence over the cookie. A malformed or invalid Bearer credential is rejected rather than falling back to Web authentication. Mobile authentication requires a configured signing secret.

Administrator dependencies require an authenticated active user with administrator privileges. Sensitive administrative mutations also revalidate authorization within their write workflow. This matters when an administrator's privileges or session state change concurrently.

Authentication is not resource authorization. Every operation on a private record or association must enforce ownership, even if the client has already hidden inaccessible actions.

See [Authentication architecture](authentication.md) and [Security](security.md) for credential handling, session lifecycle and security boundaries.

## Travel history services

### Geography and residences

Countries and cities are shared catalog entities. Country and city visits are independent personal records with required date boundaries and explicit precision.

`city_country_visit_creation.py`, `country_visit_date_expansion.py` and `country_visit_writes.py` support coordinated visit operations. A linked city visit cannot silently expand the country visit's dates. The application must validate the proposed change and its confirmation against current state.

`residences.py` and `residence_writes.py` handle historical residence periods, destination validation and overlap confirmation. Residences remain separate from visits, even when both contribute to geographic coverage.

### Trips and associations

`trips.py` manages Trip records; `trip_associations.py` manages explicit links to country visits, city visits and flights. Associations are many-to-many and do not transfer ownership of the linked record. Deleting a Trip removes its associations without deleting the travel history it organized.

### Flights and wishlist

`flights.py`, `flight_time.py` and `airport_timezones.py` handle personal flights, airport-local times and timezone-aware calculations. Airports and airlines are shared references. A flight or airport connection does not create a geographic visit.

`wishlist_entries.py` manages independent country and city wishes, including idempotent creation. Wishlist entries do not imply visits or residences.

The feature documents describe the individual workflows and validation contracts.

## Statistics architecture

`api/statistics.py` exposes derived travel information. The service layer separates broad overview calculations from specialized geographic, aviation and Trip queries.

| Area | Service modules (under `app/services/`) |
| --- | --- |
| Overview, coverage and timeline | `statistics.py` |
| Cross-feature highlights | `statistics_highlights.py` |
| Geographic rankings, milestones and personal details | `statistics_geography_rankings.py`, `statistics_geography_milestones.py`, `statistics_geography_personal_details.py` |
| Aviation overview, rankings and activity | `statistics_aviation_overview.py`, `statistics_aviation_rankings.py`, `statistics_aviation_activity.py`, `statistics_flight_activity.py` |
| Aviation record calculations and query helpers | `statistics_aviation_flight_records.py`, `statistics_aviation_queries.py` |
| Trip overview, insights and records | `statistics_trip_overview.py`, `statistics_trip_insights.py`, `statistics_trip_records.py` |
| Trip record helpers | `statistics_trip_duration_records.py`, `statistics_trip_association_records.py` |

These services use SQLAlchemy joins, aliases, distinct counts, unions and aggregate functions alongside domain calculations. Dedicated response schemas describe the resulting projections.

Statistics are derived from source records rather than maintained as an independent travel ledger. Calculations must distinguish flown from planned flights, repeated visits from distinct destinations, and Trip associations from independent records. Partial dates may make chronological milestones ambiguous; the backend must not invent an exact ordering.

Persisted geographic counting and continent preferences are not yet integrated throughout the statistics calculations. See [Statistics](../features/statistics.md) and [Preferences](../features/preferences.md).

## Account and instance management

Account operations are separated into profile updates (`account.py`), password changes (`password_change.py`), authentication session management (`auth_sessions.py`) and deletion (`account_deletion.py`). `account_security.py` provides shared account-security errors; the deletion repository checks relationship integrity before removing an account.

Initial setup, administrator-created accounts and public registration use `setup.py`, `user_creation.py`, `user_administration.py` and `registration.py`. Identity conflicts and concurrent creation must be handled without relying solely on an earlier availability check.

Public registration is governed by `registration_policy.py` and persisted instance settings. It is disabled by default and requires completed initial setup. Registration creates an account without implicitly creating an authenticated session.

`administrator_policy.py` centralizes protection of the last active administrator. `admin_authorization.py` handles authorization revalidation for sensitive mutations. Account deletion and administrator management must preserve the administrator invariant even under concurrent requests.

`instance_settings.py` manages the singleton instance configuration and its public projection. `admin_overview.py` combines runtime information, database and migration diagnostics, and aggregate counts. Database diagnostics are distinct from the static health endpoint; the administrative overview itself still depends on authentication and may be inaccessible during a database outage.

See [Account management](../features/account-management.md), [Administration](../features/administration.md) and [Privacy](../features/privacy.md).

## Preferences

`UserPreferencesService` and `UserContinentAssignmentsService` coordinate personal settings through their respective repositories. `continent_assignment_policy.py` defines allowed alternative continent assignments.

Preferences have effective defaults even when no stored preference row exists. Continent overrides belong to individual users and do not modify shared country catalog records. Choosing the catalog default removes the corresponding override.

Persistence of a preference does not guarantee that every feature consumes it. Geographic counting, continent assignment and distance-unit integration must be evaluated separately from the preference API.

## Personal data portability

Personal data export and import are account operations, not full database backup and restore mechanisms.

### Export

`PersonalExportService` uses a consistent read transaction and `PersonalExportRepository` to collect the authenticated user's records, associated catalog references, preferences and explicit relationships. The repository translates local relationships into portable identities and validates reference closure.

The versioned JSON document excludes account credentials, sessions, other users' data and instance configuration. See [Personal data export](../features/personal-data-export.md).

### Import

The import pipeline separates HTTP handling, document validation, catalog resolution, planning and persistence.

| Component | Responsibility |
| --- | --- |
| `api/personal_import.py`, `api/personal_import_responses.py` | Bounded request handling and import responses. |
| `schemas/personal_import.py`, `schemas/personal_import_result.py` | Import document and result contracts. |
| `services/personal_import_validation.py` | Strict document validation. |
| `services/personal_import_references.py` | Resolve references against existing shared catalogs. |
| `services/personal_import_remapping.py` | Translate resolved catalog references. |
| `services/personal_import_planning.py`, `personal_import_plan.py` | Build and represent changes, conflicts and warnings. |
| `services/personal_import_fingerprint.py` | Bind the preview to the input, account and relevant current state. |
| `services/personal_import.py` | Coordinate preview and confirmed execution. |
| `repositories/personal_import.py` | Read existing personal state and persist the accepted plan. |

Preview is read-only. Execution recomputes the plan under a SQLite write reservation and rejects blocked or stale previews before applying changes. Accepted changes are committed atomically. Import does not create missing shared catalog entries or silently overwrite conflicting personal records.

The preview token is a state fingerprint, not an authentication credential. Both requests require an authenticated account. See [Personal data import](../features/personal-data-import.md) for the format, limits and conflict behavior.

## Operational scripts and deployment

Reference data preparation is separate from ordinary API requests. The scripts include geographic dataset preparation and mapping validation, city import, mobile geography catalog generation, airport and airline imports, and aviation snapshot export and initialization.

`python -m scripts.initialize_catalogs` initializes missing catalogs for deployment. Countries are seeded through migrations, cities are available from bundled data, and aviation catalogs require separately provisioned snapshots. Existing nonempty catalogs are not automatically refreshed by this initialization workflow.

The Docker deployment separates migration and catalog initialization from the API and Web services. The initialization service applies Alembic revisions and then initializes catalogs; the API starts after successful completion. Nginx serves the Flutter Web build and proxies API requests to the backend.

Schema migration and catalog initialization are separate operations, not one atomic transaction. Updates require appropriate backup and recovery procedures. See [Docker deployment](../deployment/docker.md), [Configuration](../deployment/configuration.md) and [Updating](../deployment/updating.md).

## Testing and development

The backend uses pytest, pytest-cov and Ruff. `pyproject.toml` configures test discovery under `tests/`, importlib import mode, Python 3.12 lint targeting and a line length of 100.

API tests use module-local fixtures and FastAPI dependency overrides. Account, authentication and statistics tests override `get_db` and `get_settings`, then clear overrides during teardown. There is no root `tests/conftest.py`; a shared fixture module is not required merely for architectural consistency.

Regression coverage is organized around API contracts, domain rules, persistence, migrations, security and concurrent operations. Representative modules include `test_account_api.py`, `test_admin_authorization.py`, `test_visit_concurrency.py`, `test_account_deletion_concurrency.py`, `test_read_transactions.py`, `test_portable_identity_migration.py`, `test_personal_import_parser.py` and `test_statistics_api.py`.

For changes involving concurrency or data integrity, verify the resulting database state as well as the HTTP response. Migration tests should exercise Alembic revisions rather than relying exclusively on ORM schema creation. Pure domain calculations can be tested without an HTTP server.

Run the standard checks from `backend/`:

```bash
ruff format --check .
ruff check .
python -m pytest -q
```

When changing an operation, inspect the affected contract, authorization boundary, domain rules and transaction owner. Add tests for the changed behavior and update the corresponding documentation. Introduce new abstraction layers only when they solve a concrete maintenance or testing problem.

## Related documentation

- [Architecture overview](overview.md)
- [Domain model](domain-model.md)
- [Database architecture](database.md)
- [API design](api-design.md)
- [Authentication architecture](authentication.md)
- [Security](security.md)
- [Development conventions](../development/conventions.md)
- [Testing](../development/testing.md)

Editable structural diagrams and their SVG exports belong under `docs/diagrams/structural/`. They should reflect the actual dependencies and transaction boundaries rather than impose a stricter layering model than the implementation uses.
