# Security architecture

BeenAround stores personal travel histories. Visits, residences, flights, Trips and wishlists can reveal where someone has lived or traveled and when. Records are private by default. The API, rather than the Flutter interface, enforces access to those records.

This document describes the implemented security boundaries and the remaining hardening work. See [Authentication architecture](authentication.md) for credential protocols and session lifecycles. The first private Docker deployment is operational; this does not establish readiness for unrestricted Internet exposure or constitute an independent security audit.

## Trust boundaries

| Boundary | Responsibility |
|---|---|
| Client to API | Authenticate requests, authorize operations and validate untrusted input. |
| API to database | Scope queries and mutations to the acting user; preserve integrity through constraints and transactions. |
| Application to external services | Avoid sending credentials or unnecessary personal information outside the selected instance. |
| Deployment host | Protect the database, secrets, configuration, logs and backups. |

An application administrator has explicit administrative permissions, not unrestricted access to individual travel histories. A server operator with database or filesystem access has a different and substantially broader trust relationship. Application authorization cannot protect records against a compromised host or an operator with direct database access.

Passwords, session credentials, account details and travel histories require protection. Derived statistics and map layers are personal information too. Shared reference catalogs are primarily an integrity concern, but personalized annotations on those catalogs must remain user-scoped.

## API exposure

The FastAPI application is constructed by `app/main.py`. It installs CSRF middleware, optionally installs CORS middleware and registers the versioned router under `/api/v1`.

Public operations include health, setup status, initial setup, public instance information, registration and credential-based authentication flows. Public does not mean unrestricted: setup, registration and session operations have their own eligibility or credential checks.

The health endpoint returns `{"status":"healthy"}` without checking database connectivity or migration state. It is a liveness signal, not a security or readiness assessment.

Personal records, catalog queries, statistics, account operations and Trip associations require authenticated API access. Administration routes additionally require `require_api_admin`. Authentication-specific identity endpoints distinguish browser and native sessions.

FastAPI's generated documentation is not explicitly disabled by the application factory. Review its exposure and the reverse-proxy routing policy before public deployment. Hiding API documentation is not a substitute for authorization.

## Authentication and credential protection

Passwords are hashed with Argon2id. Authentication accepts a username or email and rejects incorrect credentials and inactive accounts with a common error. A dummy password verification is performed when the account cannot be found, reducing an obvious timing difference between unknown accounts and incorrect passwords.

Opaque session credentials are generated using `secrets.token_urlsafe(32)` and stored as SHA-256 hashes. The plaintext credential is delivered to the client, not retained as the database session credential. High-entropy session credentials and human-selected passwords have different hashing requirements.

### Browser sessions

The browser receives an opaque credential in the `beenaround_session` cookie. The cookie is HTTP-only, uses `SameSite=Lax`, is scoped to `/api/v1`, and is secure outside development. The backend checks the associated session and account on protected requests.

HTTP-only cookies reduce direct script access to credentials but do not prevent malicious scripts from issuing authenticated requests. HTTPS, CSRF protection and safe rendering remain necessary.

### Native sessions

Native clients use short-lived signed bearer access tokens and rotating opaque refresh credentials. Access tokens remain in memory; refresh credentials are persisted through `FlutterSecureTokenStorage` using a key derived from the selected server origin.

The backend validates the access token and checks its associated mobile session, owner, expiry, revocation state and active account. A signed token alone is insufficient to authorize a request.

For shared API dependencies, an explicit Authorization header takes precedence over a browser cookie. Invalid bearer credentials do not fall back to cookie authentication.

### Credential confinement and client lifecycle

`ApiClient` installs `AuthInterceptor` once. The interceptor restricts authenticated requests to the configured API origin and path. Native refresh and retry are limited to eligible requests; unrelated origins and non-replayable bodies must not receive authenticated retries.

`AuthCubit` coordinates concurrent refreshes and serializes secure-storage operations. Session generation checks prevent obsolete asynchronous results from being applied to a newer session. The authenticated widget subtree is keyed by user identity and session generation, separating account-specific application state.

These controls require regression coverage for redirects, server changes, concurrent login and refresh, logout and failed storage operations. An origin check on the initial request does not by itself establish safe behavior for every redirect handled by the HTTP adapter.

Local logout is attempted even when the server is unavailable. This does not guarantee server-side revocation. In particular, a failed browser logout can leave an HTTP-only cookie and server session intact. Review recovery and subsequent session restoration under these conditions.

## Setup, registration and administration

Initial setup is available while no users exist. `create_initial_admin()` acquires a SQLite `BEGIN IMMEDIATE` write reservation, checks for existing users and creates the first active administrator in one transaction. Repeated setup returns `409 Conflict`. Public registration settings do not prevent initial setup.

An uninitialized instance must not be exposed to untrusted users: the first successful setup request establishes administrative control.

Public registration is disabled by default and requires completed setup and an enabled instance policy. Registration creates a regular account rather than an administrator or an authenticated session.

Administrative authorization is enforced by the API, not by the visibility of administration controls in Flutter. Sensitive administrative mutations revalidate authorization within their write workflow. The last active administrator is protected against operations that would leave the instance without an active administrator. Deactivation and administrative password reset revoke affected sessions; demotion changes privileges without necessarily revoking sessions.

The administrative overview exposes instance-level aggregates, not individual travel histories. Future shared Trips or social features require explicit permission models rather than exceptions to existing ownership checks.

## CSRF and CORS

`CSRFMiddleware` protects unsafe requests carrying the Web session cookie, including requests that also carry a bearer token.

Its decision rules are:

- `GET`, `HEAD` and `OPTIONS` bypass the check.
- Requests without the Web session cookie bypass the check.
- Other requests require an explicitly allowed origin. `Origin` takes precedence; `Referer` is used only when `Origin` is absent.
- Missing or invalid origin information, or an empty allowlist, causes rejection with `403` and `Invalid request origin.`

Origin normalization accepts HTTP(S), normalizes host casing and default ports, and rejects credentials, invalid ports and non-origin URL components. Non-default ports remain significant.

Cookie-free login, setup and registration requests are not subject to this middleware's origin check. Review login CSRF and other pre-authentication browser scenarios separately rather than treating the middleware as universal protection.

CORS is a separate browser policy. The application installs `CORSMiddleware` only when `cors_allowed_origins` is nonempty, with credentials enabled, explicit HTTP methods and all request headers allowed. Production configuration requires an empty CORS allowlist and HTTPS CSRF origins. The supported Docker Web deployment serves the frontend and API through the same origin; cross-origin development requires deliberate configuration of both policies.

## Authorization and ownership

The acting user is derived from validated credentials. Client-provided identifiers select resources; they do not establish ownership.

| Operation | Authorization boundary |
|---|---|
| List and search personal records | Filter by the acting user. |
| Retrieve, update or delete a record | Resolve the resource within the acting user's scope. |
| Create a record | Assign ownership on the server. |
| Associate a record with a Trip | Authorize both endpoints of the association. |
| Link a city visit to a country visit | Verify ownership and geographic compatibility. |
| Produce statistics or personalized map data | Scope all contributing records and joins. |
| Manage account preferences or sessions | Restrict operations to the authenticated account. |
| Administer the instance | Require server-side administrator privileges. |

Inaccessible personal resources generally use resource-specific not-found responses rather than disclosing another account's records. Preserve each endpoint's documented error contract.

Country visits, city visits and flights exist independently of Trips. Association operations cannot transfer ownership or grant cross-account access. Removing an association or deleting a Trip preserves the underlying travel records. Explicit confirmation of a proposed date adjustment does not replace authorization or validation.

Shared countries, cities, airports and airlines are reference data. Personalized catalog annotations, reverse Trip lookups and aggregate queries must not expose another user's activity. Ownership tests must cover both sides of associations, including inconsistent cross-user relationships already present in persistence.

## Validation and integrity

Flutter validation improves usability; backend validation is authoritative. Pydantic schemas, domain rules, services and database constraints have complementary responsibilities.

SQLite connections enable foreign keys and set a 5,000 ms busy timeout. `sqlite_write_session()` uses `BEGIN IMMEDIATE`, flushes and commits successful operations, and rolls back on exceptions. Other workflows manage their own transaction boundaries. Write reservations protect check-before-write operations but do not establish authorization or guarantee success under contention.

Partial-date precision, interval validation, geographic compatibility, explicit confirmation and association integrity must survive concurrent requests. Flights and airport transit must not silently create visits. Trip suggestions must not silently create associations.

### Sensitive validation errors

`SensitiveRequestRoute` catches request validation errors and returns controlled `422` details containing only recognized error types, sanitized field locations and fixed messages. It excludes original input and validation context and sets `Cache-Control: no-store`.

The route class is currently applied to registration and sensitive account operations (password change and account deletion). Setup, browser and mobile login, mobile refresh and logout, administrative user creation and administrative password reset do not have equivalent route-level sanitization identified in the implementation.

`SecretStr` and Pydantic's `hide_input_in_errors` are useful but do not establish safe HTTP error serialization on their own. Extend and test credential-bearing request protection, including malformed JSON, unexpected fields and invalid input types, before public exposure.

### Response caching

Authentication, account, administration, instance information and personal import handlers contain explicit `Cache-Control: no-store` policies. Sensitive validation responses also use this header. No universal authenticated-response cache policy has been established.

Review personal record lists and details, statistics, personalized catalog responses and error responses. Reverse proxies and any future service-worker caching must not retain or share private API responses across accounts. Static application assets have a separate caching policy.

## Personal data lifecycle

### Export

Personal export is authenticated and scoped to the current account. The versioned JSON document contains travel records, relevant reference identities, associations and preferences. It excludes passwords, session credentials, other users' records and instance settings. Export validates reference closure and uses a consistent SQLite read transaction.

Export responses use attachment delivery and no-store headers. Native delivery uses temporary files and platform sharing; Web delivery uses browser download facilities. Once a file leaves the application, the recipient controls its storage and distribution. Temporary-file cleanup is not a guarantee that all copies have been removed.

### Import

Personal import accepts a bounded JSON document and validates its structure, references, ownership scope and conflicts. The request size limit is 20 MiB, with additional collection limits. Imports resolve references against existing catalogs rather than allowing arbitrary shared reference creation.

Preview does not write personal records. Execution requires the preview token and recomputes the import plan inside a write transaction. The token binds the preview to the user, document, options and relevant existing state; it is a consistency mechanism, not an authentication credential. Conflicting or stale plans are rejected. Successful imports preserve portable identities and commit atomically.

### Account deletion

Account deletion requires authentication and current-password verification. The service revalidates the account and session within the write workflow, enforces the last-active-administrator rule and rejects inconsistent cross-account relationships before deleting the account.

Owned records, preferences and sessions are removed through the deletion workflow and database relationships. Shared catalogs and other accounts are preserved. Browser deletion clears the session cookie when applicable.

Deletion from the live database does not erase existing backups, downloaded exports or infrastructure logs. Restoring an older backup may restore deleted accounts, earlier passwords and previously revoked sessions. Recovery procedures must account for these consequences.

See [Personal data export](../features/personal-data-export.md), [Personal data import](../features/personal-data-import.md) and [Privacy](../features/privacy.md).

## External services and local storage

The normal map experience uses bundled geographic resources, including country GeoJSON files. The native city catalog is also bundled and copied into local application storage. These reference files are distinct from personal travel records.

An experimental MapLibre page references an external demonstration style. It is launched through the separate `lib/map_experiment_main.dart` entry point; no reference from the normal application navigation was identified. Do not treat this experiment as a production map dependency.

No analytics, telemetry, crash-reporting or continuous location collection integration was identified in the application source and dependency searches. This is not a network-traffic audit or a guarantee about every transitive dependency.

External legal and project links can open in the user's browser. Future tile providers and aviation integrations may observe IP addresses, requested locations and request timing. Review those data flows before introducing them into the normal experience. Never attach instance authentication credentials to unrelated requests.

Shared preferences store local server configuration and appearance preferences. Native refresh credentials use secure storage instead. Export files and selected import documents require separate handling because they contain personal information.

## Deployment security

The supported deployment uses Docker Compose with a migration/catalog initialization service, a FastAPI service and an Nginx Web service. The API is not published directly to the host by the supplied Compose configuration. Nginx publishes the Web port on loopback by default and proxies API requests internally.

The backend runs as a non-root user. Compose drops backend capabilities and enables `no-new-privileges`; the Web service also enables `no-new-privileges`. These settings reduce privileges but do not provide complete host isolation.

Production settings reject debug mode, require a secret of at least 32 UTF-8 bytes, require HTTPS CSRF origins and reject a nonempty CORS allowlist. If a public URL is configured, its origin must be included in the CSRF allowlist. These checks do not provision TLS or verify that the reverse proxy is configured correctly.

Nginx supplies `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` and a same-origin referrer policy. Its request body limit is 20 MB. The backend starts Uvicorn with proxy-header processing disabled. Any change to forwarded-header trust must be deliberate and restricted to trusted infrastructure.

A comprehensive Content Security Policy and HSTS policy are not established by the supplied Nginx configuration. Review browser compatibility and the TLS termination layer before introducing them.

Operators must protect the database and secrets, restrict network exposure, use HTTPS for remote production access, maintain dependencies and container images, and back up data before migrations. Keep configuration and personal data outside publicly served directories and source control.

See [Docker deployment](../deployment/docker.md), [Configuration](../deployment/configuration.md) and [Updating](../deployment/updating.md).

### Backups and logging

SQLite backups contain private travel records and authentication-related data. Use a consistent backup procedure, restrict access, consider encryption at rest and test restoration. The application does not establish encrypted database or backup storage by itself. See [Backup and restore](../deployment/backup-restore.md).

Logs must not contain passwords, cookies, bearer tokens, refresh credentials or private import/export payloads. Backend logging is currently limited to selected operational failures; no dedicated authentication audit trail was identified. Flutter contains diagnostic `debugPrint` calls that interpolate exceptions, particularly in map widgets. Review the exception content and production logging behavior rather than assuming these messages are harmless.

## Security regression coverage

Existing backend test modules cover authentication, sessions, CSRF, setup, registration, administrator authorization, password-change concurrency, session-management concurrency and account-deletion concurrency. Resource tests include cross-user visit and flight mutations, Trip association access, session revocation, preference isolation and export relationship integrity.

Frontend test modules cover the authentication gateway, AuthCubit, identity synchronization, secure token storage, the authentication interceptor, session repositories and account/session interfaces.

The presence of these tests does not establish that they pass or cover every threat. Maintain negative cases with at least two accounts, and exercise both Web and native credential transports.

Run backend checks from `backend/`:

```bash
ruff format --check .
ruff check .
python -m pytest -q
```

Run frontend checks from `frontend/`:

```bash
flutter analyze
flutter test
```

Deployment verification additionally requires HTTPS, origin policy, proxy behavior, filesystem permissions, logging and recovery checks against a running instance.

## Remaining hardening work

The following items are security review priorities, not claims of completed implementation or an approved expansion of the MVP.

| Area | Remaining work |
|---|---|
| Credential validation | Extend sanitized errors to all credential-bearing endpoints and test malformed requests. |
| Authentication abuse | Implement and test effective login rate limiting. The existing window, IP-attempt and identifier-attempt settings are not consumed by an identified enforcement mechanism. |
| Private responses | Establish and verify a consistent no-store policy for sensitive API data. |
| Session lifecycle | Exercise cross-generation refresh races, redirects, storage failures and unsuccessful Web logout. |
| Browser security | Review pre-authentication CSRF, CSP, HSTS, API documentation exposure and proxy trust. |
| Authorization | Audit route dependencies and owner-scoped queries, including aggregates and association joins. |
| Operational visibility | Define privacy-preserving authentication audit events and review exception and infrastructure logs. |
| Recovery | Validate backup and restore, including the consequences of restoring old authentication state. |
| Dependencies | Review dependency and image vulnerabilities and establish an update process. |

MFA and password recovery remain potential future capabilities. Their absence must not be confused with implemented controls. Before an Internet-facing release, assess the outstanding risks against a production-like deployment and passing regression suites.

## Related documentation

- [Architecture overview](overview.md)
- [Authentication architecture](authentication.md)
- [API design](api-design.md)
- [Backend architecture](backend.md)
- [Frontend architecture](frontend.md)
- [Domain model](domain-model.md)
- [Database architecture](database.md)
- [Administration](../features/administration.md)
- [Account management](../features/account-management.md)
- [Architecture decisions](../decisions/README.md)
