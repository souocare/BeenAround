# Development Conventions

## 1. Purpose

BeenAround is a self-hosted, multi-user travel-history application. Its engineering conventions should make changes easy to review, safe for existing user data, and consistent across Flutter and FastAPI without imposing unnecessary abstraction.

The core priorities are:

- Domain correctness over convenience shortcuts.
- Privacy and authorization from the beginning.
- One authoritative implementation of shared business rules.
- Explicit API contracts and stable data semantics.
- Clear ownership of state, transactions, and failures.
- Small, well-tested, documented changes.

This guide defines **how to contribute code**. For the existing implementation, see [Backend Architecture](../architecture/backend.md), [Frontend Architecture](../architecture/frontend.md), [Domain Model](../architecture/domain-model.md), and [API Design](../architecture/api-design.md). For the verification matrix, see [Testing](testing.md).

## 2. Applying these conventions

Domain invariants and security requirements are mandatory. Style and organization guidelines should be applied pragmatically to new or modified code. Existing patterns are preferable to unrelated refactors unless they violate correctness, security or an accepted architecture decision.

## 3. Repository layout and boundaries

The repository is organized as follows:

```text
BeenAround/
├── backend/
│   ├── app/
│   │   ├── api/          # HTTP routes and dependencies
│   │   ├── core/         # Settings, credentials and security helpers
│   │   ├── db/           # Engine, sessions and write transactions
│   │   ├── domain/       # Reusable business rules
│   │   ├── middleware/   # HTTP middleware
│   │   ├── models/       # SQLAlchemy persistence models
│   │   ├── repositories/ # Database access
│   │   ├── schemas/      # Pydantic contracts
│   │   └── services/     # Use-case coordination
│   ├── migrations/
│   ├── scripts/
│   └── tests/
├── frontend/
│   ├── lib/
│   │   ├── app/          # Bootstrap, shell, theme, shared app UI
│   │   ├── core/         # Shared network, config and models
│   │   └── features/     # Feature-oriented modules
│   └── test/
└── docs/                 # Official documentation
```

Official documentation belongs under the repository-root `docs/`, not a second `backend/docs/` or `frontend/docs/` tree.

Place feature logic near its feature. Put code in shared `core/` or `app/` only when genuinely shared; avoid creating a generic framework for a single use case. Keep scripts, database migrations, and runtime application logic distinct.

## 4. Naming and code style

Prefer terminology that matches the domain and existing code: `CountryVisit`, `CityVisit`, `Residence`, `Flight`, `Trip`, `WishlistEntry`, and association records. Do not casually rename a domain concept across layers.

| Area | Preferred convention for new code |
| --- | --- |
| Python modules/functions/variables | `snake_case` |
| Python types/classes | `PascalCase` |
| Python constants | `UPPER_SNAKE_CASE` |
| Dart files/variables/methods | `snake_case.dart`, `lowerCamelCase` |
| Dart classes/enums | `UpperCamelCase` |
| Dart constants | Follow `dart format` and existing Dart conventions |
| API resource URLs | Consistent lowercase resource naming, under `/api/v1` |
| Test names | Describe behavior and failure case, not implementation minutiae |
| Documentation paths | Lowercase descriptive `kebab-case.md` |

**Do not invent a competing naming standard** for endpoints, payload fields, or database columns. Inspect the existing router, Pydantic schema, or SQLAlchemy model and preserve public contracts unless a deliberate migration is approved.

Use English for identifiers, comments, commit messages, user-facing technical errors where the project currently does so, and official project documentation. Prefer precise names over abbreviations. Comments should explain *why* an unusual rule or workaround exists, not narrate obvious code.

### Formatting tools

Backend (from `backend/`):

```bash
ruff format --check .
ruff check .
```

Frontend (from `frontend/`):

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
```

For intentionally formatting changed code, use `ruff format <paths>` or `dart format <paths>`. The tool configuration is authoritative. Ruff targets Python 3.12, uses a 100-character line length, double quotes and space indentation, and enables E, F, I, UP, B and SIM lint families. Dart analysis includes `package:flutter_lints/flutter.yaml` without active local rule overrides.

## 5. Backend responsibility boundaries

The backend separates `api`, `schemas`, `services`, `domain`, `repositories`, `models`, and `db`. This is a **pragmatic layered organization**, not a promise that every request traverses each layer.

### API handlers

Keep route handlers focused on HTTP concerns: dependency resolution, request/response schemas, invoking an application operation, and mapping outcomes to status codes. They should not duplicate rules for visit dates, overlaps, Trip associations, or flight time calculations.

Avoid trusting a `user_id` supplied by a client when resolving the owner of a private resource. Resolve the authenticated principal through the established dependency mechanism.

### Pydantic schemas

Use schemas for request validation and serializable response contracts. Keep persistence models and public API schemas separate. Preserve distinctions between omitted fields and explicit `null` in PATCH requests, especially for flight editing and nullable optional fields.

Never change a response field or enum value based solely on convenience for a single Flutter screen. Treat this as a contract change requiring backend, frontend, tests, and documentation review.

### Domain logic

Shared invariants belong in the authoritative backend domain/application logic. The tree already contains modules such as `visit_dates.py`, `visit_date_constraints.py`, `city_country_visit_association.py`, `trip_dates.py`, `flights.py`, and `residences.py`.

Prefer pure, independently testable functions for date comparison, classification, compatibility, and distance calculations where feasible. Services coordinate work; repositories persist data. Do not scatter equivalent calculations across routes and widgets.

### Services and repositories

Services should coordinate use cases, decisions, and multi-record operations. Repositories should encapsulate persistence access and explicit owner scoping. Avoid adding service or repository layers when a small, well-contained operation has no corresponding complexity: follow the existing feature pattern.

A correct UI filter is not authorization. Backend operations must enforce access to each private record, including both sides of a Trip association.

### Database models and transactions

SQLAlchemy models express persisted entities and relationships. Schema changes belong in reviewed Alembic migrations. Do not rely on application startup to create or upgrade production tables implicitly.

`db/session.py` configures a synchronous SQLAlchemy engine and request-scoped sessions, with SQLite `foreign_keys=ON` and `busy_timeout=5000`. `db/write_transactions.py` provides a dedicated SQLite `BEGIN IMMEDIATE` context manager.

For SQLite writes whose correctness depends on first reading current records (for example uniqueness/overlap or confirmation-sensitive operations), use the established transaction strategy consistently and preserve rollback/atomicity. Do not assume that every write must use this helper; inspect the current implementation and service contract first.

For confirmation-sensitive writes, recheck ownership, current values and conflict conditions inside the reserved write transaction. A preview is not a reservation. The shared write helper flushes and commits on successful completion and rolls back on exceptions; callers must not commit intermediate changes. Use the existing read transaction helper for operations requiring a consistent multi-query snapshot, such as personal data export.

Keep transaction boundaries explicit: avoid hidden commits across helpers that should form one atomic operation. Do not swallow database exceptions into success responses.

## 6. Domain invariants that no feature may bypass

The following are domain invariants:

1. Country visits and city visits may occur multiple times for the same destination.
2. Visits, flights, and residences exist without a Trip. A Trip organizes history; it does not own a visit or flight's lifetime.
3. Trip associations are explicit. Date matching may suggest a Trip but must never link records automatically.
4. Airport transit does **not** mark a country or city as visited.
5. Partial/approximate historical dates retain their precision; avoid inventing missing day or month values.
6. The visit model requires start and end date information for CountryVisit and CityVisit while supporting year/month/day precision. Check their exact schema rules before editing related code.
7. CityVisit–CountryVisit association is explicit. Any proposed CountryVisit date expansion requires user confirmation; do not change it silently.
8. Been, Lived, and Wish remain independent states. A residence or wishlist entry must not manufacture a visit record.
9. Every personal record must respect user ownership and privacy by default.
10. Aggregate views such as Map and Statistics must derive their semantics from existing records without mutating travel history.
11. Preserve the distinction between internal IDs and portable record identities. Portable IDs are scoped by owner and record type; they do not grant access to a record.
12. Personal data import is a non-destructive merge. Preview and explicit confirmation are separate operations; confirmation must rebuild and validate the plan inside the write transaction before persisting it.
13. Residence intervals use day or month precision. Overlap confirmation must reflect the current records, not an obsolete proposal. Trips may have optional date boundaries; do not impose visit date requirements on Trips.

For detailed rules, refer to [Domain Model](../architecture/domain-model.md) and the individual [feature documents](../features/). Where two historical documents disagree, verify the current code and most recent accepted decision before changing behavior.

## 7. API contracts and error handling

`app/api/router.py` mounts feature routers under `/api/v1`; `GET /api/v1/health` returns `{"status": "healthy"}`.

- Keep resource URLs and method semantics consistent with existing endpoints; do not invent a new route to avoid sharing an existing service.
- Use explicit Pydantic request/response types and meaningful HTTP status codes.
- Preserve `400`/validation, `401`, `403`/`404`, and `409` distinctions according to current endpoint behavior; exact mappings are contract-specific and must be checked.
- Avoid leaking credentials, internal SQL, tracebacks, or another user's resource existence in public errors.
- Handle expected conflicts (including date-confirmation cases) deliberately; reserve unexpected failures for server-side logging.
- Never treat a frontend success notification as proof of persistence when the API operation failed.

Repeated creation of an existing Trip association is a successful idempotent operation, not a conflict. Preserve endpoint-specific semantics rather than applying a universal error mapping.

When adding/changing a route, update backend tests, consuming Flutter repositories/models, and [API Design](../architecture/api-design.md). Explicitly check pagination, filters, optional fields, idempotency, and error structure where relevant.

## 8. Flutter feature organization

The frontend uses `lib/app/`, `lib/core/`, and `lib/features/`, with several modules split into `application/`, `data/`, `domain/`, and `presentation/`.

| Location | Preferred responsibility |
| --- | --- |
| `presentation/` | Widgets, pages, layout, dialogs, formatting, user interactions |
| `application/` | Cubits/state, workflows, async orchestration |
| `domain/` | Typed feature concepts and domain-facing interfaces where useful |
| `data/` | API repositories, remote/local data sources, serialization |
| `app/` | Application bootstrap, shell, theme, truly app-wide UI |
| `core/` | Shared network/configuration/types/widgets with multiple consumers |

Avoid mechanically creating four folders and three interfaces for trivial components. Keep feature internals private to their feature when practical. Share a component only after there is a real cross-feature use case.

### Cubits and state

Prefer focused, independently testable Cubits for meaningful feature workflows; use local widget state for ephemeral UI behavior.

- Model loading, ready, empty, conflict/confirmation, and failure states explicitly when needed.
- Avoid navigation or network side effects from widget `build()`.
- Cancel, invalidate, or ignore stale asynchronous responses after retry, switching server, or disposal.
- Do not let one large Cubit become the owner of unrelated features.
- Surface recoverable errors without discarding valid previously loaded data unnecessarily.

`AppBootstrapCubit` uses a request-generation counter to ignore obsolete probe results. This is a useful pattern, **not** a requirement to copy its exact mechanism everywhere.

### Networking and authentication

`ApiClient` uses Dio, server-derived base URLs, configured timeouts, and a separately installed `AuthInterceptor`. Use existing network infrastructure rather than instantiating unrelated unauthenticated clients inside individual widgets.

Never send mobile bearer credentials to an unrelated origin or non-API endpoint. Preserve Web cookie/CSRF behavior and mobile token handling according to the current authentication implementation. Verify the interceptor and auth gateway before modifying refresh/retry behavior.

### Navigation and visuals

The authenticated shell currently exposes **Explore, Trips, Map, Statistics, Profile**. The shell uses top navigation at widths **>= 800 logical pixels**, with mobile bottom navigation and an iOS-specific native adaptive bar where applicable.

- Extend the established navigation shell; avoid adding parallel routing systems without a documented need.
- Use `AppTheme`, `AppColors`, and `AppTokens` in `lib/app/theme/` instead of scattering arbitrary colors/spacing throughout features.
- Preserve Dark, Light, and System preferences and accessible contrast.
- Verify Web, iOS, and Android layouts for changes to shared widgets.
- Follow existing patterns for confirmation dialogs, loading/empty/error states, and record actions.
- Keep MapLibre-specific rendering and native platform constraints isolated from general application widgets.

## 9. Cross-cutting security and privacy

Travel history is private by default. Apply **least privilege** in every new operation.

- Authenticate protected endpoints and check ownership at the backend boundary.
- Validate the owner of both Trip and associated record before creating/removing a link.
- Never expose another user's data through list filters, search, Map projections, statistics, or error messages.
- Do not log passwords, session secrets, bearer tokens, cookies, precise travel history payloads, or sensitive headers.
- Do not embed secrets in Dart sources, committed `.env` files, documentation examples, or test fixtures.
- Treat CSRF and CORS as distinct mechanisms. The application installs `CSRFMiddleware`; verify exact enforcement in its implementation before modifying it.
- Prefer secure default configuration and explicit operator action for deployment exposure.

See [Authentication Architecture](../architecture/authentication.md) and [Security](../architecture/security.md) for threat models and platform-specific handling.

## 10. Working with data, imports, and migrations

Reference catalogs (countries, cities, airports, airlines) are distinct from personal travel records. Importers must preserve stable identifiers and must not overwrite personal history or reinterpret an airport as a visited destination.

Personal exports must exclude credentials, sessions and other users' data. Resolve portable references within the importing user's scope and preserve existing record identities. Keep catalog initialization separate from catalog replacement; initialization must not overwrite populated catalogs. Aviation snapshots are separately provisioned and required by the current initializer for empty aviation tables. See [Getting Started](getting-started.md) and [Personal Data Import](../features/personal-data-import.md).

For a database change:

1. Identify the domain and API semantics that necessitate the change.
2. Update the SQLAlchemy model and create an explicit Alembic revision.
3. Review data backfills, uniqueness constraints, foreign keys, indexes, and rollback/recovery expectations.
4. Test both fresh database creation **via migrations** and supported upgrade paths where applicable.
5. Recheck any SQLite-specific limitations, especially table recreation and locking.
6. Update affected API schemas, repositories, tests, and documentation.

**Do not** edit a committed historical Alembic revision as a substitute for a new migration when deployed databases may already have applied it. Make changes in logical migrations that can be audited.

For scripts under `backend/scripts/`, distinguish development data preparation from operations that modify a live instance. Confirm import idempotency and data licensing before introducing new sources.

## 11. Testing conventions and quality gates

Each behavioral change should include the smallest meaningful automated regression coverage. Choose tests by responsibility:

| Change | Minimum relevant verification |
| --- | --- |
| Pure date/geographic rule | Domain unit tests, edge and precision cases |
| Service/repository change | Persistence or integration tests, failure/rollback paths |
| Protected API endpoint | Authenticated/unauthenticated and cross-user cases |
| Trip/visit association | Duplicate, incompatible, ownership and explicit-confirmation paths |
| Flutter Cubit | State transitions, errors, retry, stale-response cases |
| Widget or navigation | Widget interaction and responsive-layout tests |
| Migration | Upgrade/integrity check plus affected backend tests |
| Map/statistics logic | Projection/deduplication/filter correctness; no history mutation |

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

`python -m pytest` is preferred to avoid accidentally using a different interpreter. Some renderer/device tests require additional integration or manual verification; a successful unit suite does not imply full native-map coverage. See [Testing](testing.md).

## 12. Git and review workflow

Prefer **small, reviewable increments**. A standard change follows this sequence:

1. Inspect the relevant current files and tests; do not assume old notes are current.
2. State the intended user behavior, domain invariants, and affected contracts.
3. Make the smallest coherent change with clear boundaries.
4. Add or update automated tests.
5. Run formatting, analysis/linting, and focused tests; run broader suites before completion.
6. Review the actual diff, including migrations and documentation.
7. Commit the logical change separately.

Useful read-only review commands (run from the repository root unless stated otherwise):

```bash
git status --short
git diff --check
git diff --stat
git diff
git diff --cached
```

Use imperative, scoped commit messages that describe the behavior changed, e.g. `fix(trips): reject cross-user associations`. Recent commits follow a Conventional Commits-style pattern, including `feat(deployment):`, `fix(dev):`, `refactor(ui):` and unscoped `docs:`. Continue this pattern where useful. No automated commit-message enforcement, tracked GitHub workflow or pre-commit configuration is established by this guide.

Do not mix mass formatting, unrelated refactors, schema changes, and feature behavior into one hard-to-review commit. Never commit `.env`, database snapshots containing real travel history, access tokens, generated local caches, or private project handoff material.

## 13. Documentation and architecture decisions

Documentation is part of the change, not a later cleanup task.

- Keep official Markdown in repository-root `docs/`, linked through `docs/README.md`.
- Update feature docs for user-visible workflows, validations, and API dependencies.
- Update architecture docs when ownership, dependency, transaction, or security boundaries change.
- Record significant trade-offs in lightweight [Architecture Decision Records](../decisions/README.md).
- Distinguish **implemented**, **planned**, **deprecated**, and **requires verification** functionality.
- Keep paths and commands relative to the expected working directory.
- Verify example payloads against real Pydantic/Dart models before presenting them as executable examples.

`PROJECT_CONTEXT_BeenAround.md` is a private development handoff and decision history, **not** the public documentation source. Keep it aligned after meaningful milestones without copying its entire historical narrative into public docs.

When diagrams are introduced, editable `.drawio` files will be the source of truth, with corresponding SVG exports under `docs/diagrams/exports/`. Do not generate placeholder diagram files or maintain separately edited versions of the same diagram.

## 14. Common anti-patterns to avoid

- Calling a route handler from another route instead of sharing the underlying use case.
- Duplicating date/Trip/business rules in UI, services, and repositories.
- Automatically creating a country visit from a flight or airport transit.
- Deleting a historical travel record when removing a Trip or association.
- Silently changing user-entered dates or inferring false precision.
- Updating multiple interdependent records without an intentional transaction.
- Trusting frontend filtering for privacy or authorization.
- Catching all exceptions and returning success/empty data as though nothing failed.
- Coupling a reusable widget to feature-specific networking.
- Introducing generic abstractions without a demonstrated second use case.
- Refactoring unrelated files as part of a targeted bug fix.
- Documenting planned functionality as already implemented.

## 15. Before submitting a change

Check the actual diff against the affected domain rules, API contracts, authorization boundaries and transaction semantics. Verify relevant tests and documentation links. Report any checks that could not be run, including platform-specific validation. Do not describe a proposed CI gate as an existing automated check.

See [Contributing](contributing.md) for the contribution workflow and [Testing](testing.md) for test strategy.
