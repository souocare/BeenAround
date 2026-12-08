# Architecture overview

BeenAround is a self-hosted application for recording and exploring personal travel history. A Flutter client communicates with a FastAPI server over a versioned REST API. The server manages accounts, travel records, reference catalogs and the rules that connect them. SQLite stores the application data.

The application supports multiple users, with personal travel history private by default. It targets iOS, Android and the web from a shared Flutter codebase. Shared Trips remain future work.

This page describes the main components and their boundaries. The linked architecture and feature documents cover implementation details and individual contracts.

## Technology stack

| Area | Technology | Role |
|---|---|---|
| Client | Flutter, Dart | Cross-platform user interface |
| State management | `flutter_bloc` | Application and presentation state |
| HTTP client | Dio | REST API communication |
| Maps | MapLibre | Geographic rendering |
| Server | FastAPI | HTTP API and application operations |
| API schemas | Pydantic | Request and response validation |
| Persistence | SQLAlchemy 2, SQLite | Models, transactions and storage |
| Migrations | Alembic | Database schema evolution |
| Web serving | Nginx | Flutter assets and API reverse proxy |
| Deployment | Docker, Docker Compose | Source-based self-hosted installation |
| Backend quality | pytest, Ruff | Automated tests and code checks |
| Frontend quality | Flutter test and analysis tools | Dart and Flutter validation |

## System boundaries

In the Docker deployment, Nginx serves the compiled Flutter web application and forwards requests under `/api/` to FastAPI. Browser requests use the same origin as the web application. Native clients connect to the configured server origin, using the same API through the deployment's HTTP entry point.

The request path separates four responsibilities:

1. Flutter handles navigation, forms, visualizations and user-facing state.
2. Dio sends requests to the REST API.
3. FastAPI validates requests, resolves authentication and invokes application operations.
4. Backend services, domain logic and persistence components enforce rules and read or update SQLite.

The client validates input for immediate feedback, but the backend remains authoritative for access control and domain rules. Maps and statistics are derived views, not independent sources of travel history.

The API is mounted at `/api/v1`. `GET /api/v1/health` returns `{"status": "healthy"}` when the application responds. This endpoint does not test database connectivity or migration compatibility.

## Backend structure

The server code lives in `backend/app/`:

| Path | Responsibility |
|---|---|
| `main.py` | Application creation, middleware and router registration |
| `api/` | HTTP endpoints, request dependencies and HTTP-specific helpers |
| `schemas/` | Pydantic request and response contracts |
| `services/` | Application operations and coordination |
| `domain/` | Domain-specific rules and calculations |
| `repositories/` | Data-access operations |
| `models/` | SQLAlchemy persistence models |
| `db/` | Engine, sessions, transaction helpers and diagnostics |
| `core/` | Configuration and shared security utilities |
| `middleware/` | HTTP middleware |
| `data/` | Bundled reference data |

The API covers setup, authentication, registration, account management, instance information, administration, preferences, personal data portability, geographic and aviation catalogs, travel records, Trip associations and statistics.

Services coordinate operations that involve multiple records or require transactional consistency. Repositories provide data access without making the HTTP layer responsible for persistence rules.

SQLite connections enable foreign-key enforcement and a 5,000 millisecond busy timeout. Explicit write transactions using `BEGIN IMMEDIATE` protect operations that must inspect existing state before changing it. Explicit read transactions support consistent snapshots for operations such as personal data export. These mechanisms do not remove SQLite's single-writer limitation.

See [Backend architecture](backend.md) and [Database architecture](database.md).

## Frontend structure

The Flutter source is organized under `frontend/lib/`:

| Path | Responsibility |
|---|---|
| `app/` | Application composition, bootstrap, shell, theme and shared application widgets |
| `core/` | Server configuration, networking, shared models, formatting and reusable UI |
| `features/` | Feature-specific presentation, application state, domain objects and data access |

The current feature directories are:

- Travel history: `explore`, `geography`, `flights`, `residences`, `trips`, `wishlist`.
- Visualization: `map`, `statistics`.
- Identity and configuration: `auth`, `server_setup`, `account`, `sessions`, `preferences`, `profile`, `administration`, `legal`.

Not every feature requires identical internal layers. The boundaries follow the responsibilities of each feature rather than a mandatory directory template.

### Startup and server selection

The bootstrap flow resolves the server configuration, probes connectivity and determines whether the user needs server selection, first-run administrator setup or authentication. It also handles unavailable or incompatible servers.

The deployed web client uses its own origin. Native clients use a saved server configuration. Dio centralizes HTTP configuration, while the authentication interceptor applies platform-specific credential handling to requests within the configured API boundary.

The server probe checks the health and setup response contracts. It does not negotiate semantic versions or guarantee compatibility with every endpoint.

### Navigation and appearance

The authenticated shell provides five destinations:

| Destination | Responsibility |
|---|---|
| Explore | Browse and manage travel history and wishlist entries |
| Trips | Organize journeys through explicit record associations |
| Map | Explore geographic history and flight routes |
| Statistics | Inspect geographical, aviation and travel metrics |
| Profile | Manage identity, security, preferences, personal data and administrative access |

The shell adapts navigation to available width and platform. Dark, light and system theme preferences are supported. Profile provides access to account management, sessions, preferences, personal data operations, legal information and administrator-only tools.

See [Frontend architecture](frontend.md) and [Profile](../features/profile.md).

## Domain rules

Shared catalogs identify countries, cities, airports and airlines. User-owned records describe visits, residences, flights, Trips and wishlist entries. Account preferences and authentication sessions also belong to individual users; instance settings apply to the installation.

The following rules define the travel model:

- Travel history exists independently of Trips. Trips organize existing country visits, city visits and flights rather than owning them.
- Trip associations are explicit. Suggestions based on dates never create associations automatically. A visit or flight may belong to more than one Trip.
- Repeated visits are separate records. Date precision is retained according to each record type's contract rather than inventing missing details.
- Airport transit does not establish a country visit. Links between city and country visits follow explicit domain rules.
- Wishlist entries express intent, not evidence of travel.
- Personal records remain scoped to their owner. Administrative privileges do not establish a general right to browse another user's travel history through the application.

Personal travel records also carry stable portable identities for export and import. These identities allow records to be recognized across installations without relying on matching internal database identifiers.

See [Domain model](domain-model.md) and [Architecture decisions](../decisions/README.md).

## API, authentication and security

FastAPI exposes a versioned REST API with explicit Pydantic contracts. Most operations exchange JSON; personal data export returns a JSON attachment, and import accepts a bounded JSON document.

Web authentication uses persistent server-side sessions and HttpOnly cookies. Native authentication uses signed access tokens and rotating refresh credentials backed by persistent sessions. The backend checks identity, account status and authorization independently of the Flutter interface.

Cookie-authenticated unsafe requests are subject to CSRF origin validation. Production configuration requires a sufficiently strong secret, HTTPS trusted origins and disabled debug mode. The normal Docker web deployment uses same-origin requests rather than cross-origin API access.

The first-run setup establishes the initial administrator. Administrators can manage accounts, registration policy and instance settings. Public registration is disabled by default. Administrative operations enforce additional authorization and last-active-administrator safeguards.

Application-level privacy does not prevent an operator with direct access to the host, database or backups from accessing stored information. Secure deployment and storage remain operator responsibilities.

See [API design](api-design.md), [Authentication architecture](authentication.md), [Security architecture](security.md) and [Administration](../features/administration.md).

## Geographic data, maps and statistics

Reference catalogs provide stable identifiers for geographic and aviation entities. Map geometry is separate from record identity. Countries and cities are initialized from bundled data; an empty aviation catalog requires separately provisioned airport and airline snapshots in the Docker deployment.

MapLibre renders geographic views using the application's map data. Filters and selections change presentation, not travel history.

Statistics are computed from user-owned records. A record associated with several Trips does not become several independent visits or flights. Aviation statistics distinguish completed flights from planned travel. Geographic counting rules and date precision affect the interpretation of individual metrics.

Account preferences include country-counting conventions and supported continent overrides. These settings are persisted, but their integration into Explore, Map and Statistics is not yet complete. Shared geographic catalogs are not rewritten when a user changes a preference.

See [Geography data](../GEOGRAPHY_DATA.md), [Map](../features/map.md), [Statistics](../features/statistics.md) and [Preferences](../features/preferences.md).

## Personal data lifecycle

Users can manage their account, change passwords, inspect and revoke other sessions, export personal travel data, import compatible exports and delete their account.

The portable export format includes personal records, their associations, required catalog references and preferences. It excludes credentials, sessions and other users' information. Import resolves references against the destination catalogs, previews changes and conflicts, and validates the preview again before committing changes transactionally. Preferences are imported only when requested.

Personal export is not an instance backup. Instance recovery requires the database and the deployment configuration needed to operate it. Account deletion removes the user's application records subject to integrity and administrator safeguards; existing backups and downloaded exports are outside that operation.

See [Account management](../features/account-management.md), [Personal data export](../features/personal-data-export.md), [Personal data import](../features/personal-data-import.md) and [Privacy](../features/privacy.md).

## Deployment and operations

The source-based Docker Compose deployment defines three services:

| Service | Responsibility |
|---|---|
| `beenaround-migrate` | Run Alembic migrations and initialize reference catalogs before API startup |
| `beenaround-api` | Serve the FastAPI application using a single Uvicorn worker |
| `beenaround-web` | Serve Flutter web assets and proxy API requests through Nginx |

The API starts after the migration service completes successfully. The web service depends on the API health check. Migrations are not performed by the FastAPI lifespan handler.

SQLite data persists in a host-mounted directory, independently of container replacement. Deployment configuration and secrets remain outside the application images. The default published web port binds to loopback; remote access requires deliberate network and HTTPS configuration.

Administrative diagnostics expose application runtime information, database connectivity, migration revisions and aggregate counts. They complement container logs but do not constitute independent monitoring or database integrity checks.

Docker packaging and private deployment are implemented. Public image distribution, automated release workflows and a formal client-server compatibility policy remain future work. Backup, restore and rollback procedures are documented, but their complete operational workflows still require end-to-end validation. Internet-facing deployment requires further security review.

See [Docker deployment](../deployment/docker.md), [Configuration](../deployment/configuration.md), [Backup and restore](../deployment/backup-restore.md), [Updating](../deployment/updating.md) and [Troubleshooting](../deployment/troubleshooting.md).

## Development and documentation

Backend and Flutter tests accompany static analysis. Changes to ownership, dates, associations, authentication, transactions or API contracts should include regression coverage for the affected behavior. Architecture documentation describes the implemented system; ADRs record the reasoning behind major decisions.

See [Testing](../development/testing.md), [Development conventions](../development/conventions.md) and the [documentation index](../README.md).

Editable architecture diagrams will be maintained as Draw.io files under [docs/diagrams](../diagrams/README.md), with SVG exports for Markdown. Diagram creation is scheduled after documentation consolidation and before the next release-preparation milestone (M11).
