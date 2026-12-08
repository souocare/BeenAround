# Authentication architecture

> **Status:** Implemented; reviewed against current backend and Flutter source.
> **Reviewed:** 2026-12-04.

BeenAround uses server-managed accounts and persistent authentication sessions. Web and native clients share the same identity model but use different credentials: an opaque browser cookie on Web, and a short-lived access token with an opaque refresh credential on native platforms.

The backend remains responsible for authentication and authorization. Flutter manages the client session lifecycle and presentation state; neither a locally stored identity nor a visible administrative control grants permission to access server resources.

For the user-facing workflow, see [Authentication and first-run setup](../features/authentication.md). For cross-feature protections, see [Security](security.md).

## Responsibilities

| Component | Responsibility |
| --- | --- |
| `app/api/auth.py` | Login, registration, identity, refresh, logout and session management endpoints. |
| `app/api/dependencies.py` | Resolve authenticated sessions and enforce administrative access. |
| `app/services/authentication.py` | Verify account credentials and active account status. |
| `app/services/auth_sessions.py` | Create, resolve, rotate and revoke persistent sessions. |
| `app/repositories/auth_sessions.py` | Session queries and conditional persistence operations. |
| `app/core/security.py` | Argon2id password hashing and verification. |
| `app/core/session_credentials.py` | Generate and hash opaque session credentials. |
| `app/core/access_tokens.py` | Issue and validate signed access tokens. |
| `app/middleware/csrf.py` | Validate origins for applicable cookie-bearing requests. |
| `AuthenticationGateway` | Compose server-scoped authentication dependencies and authenticated application state. |
| `AuthCubit` | Restore sessions, accept login, refresh credentials, synchronize identity and sign out. |
| `AuthInterceptor` | Restrict credential attachment and coordinate eligible authentication retries. |

Backend paths in this document are relative to `backend/`; Flutter paths are relative to `frontend/`.

## Account establishment

First-run setup is available while no user exists. `create_initial_admin()` acquires a SQLite write reservation with `BEGIN IMMEDIATE`, checks again whether any account exists, creates an active administrator and commits. An unsuccessful operation rolls back. Concurrent setup attempts cannot independently create the first administrator through this workflow.

Public registration is a separate operation governed by the instance registration policy and completion of initial setup. It creates an active, non-administrator account. Neither setup nor registration establishes an authentication session. The user must subsequently sign in.

Administrators can also create accounts through the administration interface. See [Administration](../features/administration.md).

### Password verification

`AuthenticationService` resolves a login by username or email and verifies the password using Argon2id. Unknown accounts undergo a dummy Argon2 verification to reduce timing differences. Incorrect passwords, unknown accounts and inactive accounts produce the same invalid-credentials error.

The login request accepts a login string of 1–320 characters and a password of 1–1024 characters. These are login input constraints, not the password policy for newly created accounts. Password creation and change have separate validation rules.

Authentication responses expose the user's UUID, username, optional display name and administrator status. They do not expose password hashes or email addresses. The account information endpoint has a separate response contract.

## Persistent sessions

`AuthSession` represents both Web and Mobile sessions in `auth_sessions`.

| Field | Meaning |
| --- | --- |
| `id` | Session UUID. |
| `user_id` | Owning account; foreign key with deletion cascading. |
| `session_type` | `web` or `mobile`. |
| `credential_hash` | Unique, indexed SHA-256 hexadecimal digest of the opaque credential. |
| `expires_at` | Absolute session expiry. |
| `last_used_at` | Last recorded creation or mobile credential rotation time; nullable. |
| `revoked_at` | Revocation timestamp; null for sessions not revoked. |
| `created_at`, `updated_at` | Persistence timestamps supplied by `TimestampMixin`. |

Opaque credentials are generated with `secrets.token_urlsafe(32)`, using 32 random bytes. Only their SHA-256 digests are persisted. Password hashing and session credential hashing serve different purposes: passwords require a deliberately expensive password hash, whereas session credentials are generated with high entropy.

A session is eligible for authentication only while it is unrevoked, unexpired, of the expected type and associated with an active account. SQLite datetimes are normalized to UTC where required by session validation.

### Lifetime semantics

The configuration defaults are:

| Setting | Default | Effect |
| --- | --- | --- |
| `BEENAROUND_ACCESS_TOKEN_EXPIRE_MINUTES` | 15 | Lifetime of a newly issued native access token. |
| `BEENAROUND_SESSION_IDLE_EXPIRE_DAYS` | 30 | Lifetime of a newly created persistent session. |

Despite its name, `session_idle_expire_days` currently establishes a fixed expiry, not a sliding inactivity timeout. Session creation sets `expires_at` and `last_used_at`. Ordinary authenticated requests do not extend expiry or update `last_used_at`. Mobile refresh updates `last_used_at` and replaces the credential hash, but does not extend `expires_at`.

Consequently, a recently issued access token cannot keep an expired persistent session valid. The session list's last-used timestamp should not be interpreted as a complete record of user activity.

## Web authentication

Web login creates a persistent Web session and returns the authenticated user. The response sets the following cookie:

| Property | Value |
| --- | --- |
| Name | `beenaround_session` |
| Value | Opaque session credential |
| `HttpOnly` | Enabled |
| `Secure` | Enabled outside the development environment |
| `SameSite` | `Lax` |
| Path | `/api/v1` |
| Max age | Configured session lifetime in seconds |
| Domain | Not explicitly set; host-only cookie |

The browser handles cookie storage and transmission. Flutter Web does not persist the credential in application storage. Its HTTP adapter enables credentialed requests.

| Method | Path (relative to `/api/v1`) | Result |
| --- | --- | --- |
| POST | `/auth/login` | User response and session cookie. |
| GET | `/auth/me` | Current Web identity. |
| POST | `/auth/logout` | Revoke current Web session and clear cookie; 204. |

Successful login and logout responses explicitly disable caching with `Cache-Control: no-store`. This is not a blanket cache policy for every authenticated endpoint.

### CSRF protection

`CSRFMiddleware` checks requests carrying the Web session cookie unless the method is GET, HEAD or OPTIONS. The check is based on cookie presence, not on which authentication dependency ultimately resolves the request. A request carrying both a cookie and a Bearer credential is therefore not automatically exempt.

The middleware validates the Origin header against configured allowed origins. Referer is used only when Origin is absent. Missing or unacceptable origin information results in HTTP 403 with `Invalid request origin.`. Origin normalization accounts for scheme, host and port; it does not permit arbitrary paths or credentials in configured origins.

CSRF and CORS are separate controls. Production uses same-origin Web/API deployment, requires HTTPS CSRF origins and disallows configured cross-origin CORS access. Development can use explicitly configured cross-origin access. See [Configuration](../deployment/configuration.md).

## Native authentication

Native clients use a signed JWT access token in the `Authorization: Bearer` header and an opaque refresh credential associated with a persistent Mobile session.

| Method | Path (relative to `/api/v1`) | Result |
| --- | --- | --- |
| POST | `/auth/mobile/login` | Access token, refresh token, lifetime and user. |
| GET | `/auth/mobile/me` | Current Mobile identity. |
| POST | `/auth/mobile/refresh` | Rotated refresh credential and new access token. |
| POST | `/auth/mobile/logout` | Revoke the session associated with the submitted refresh credential; 204. |

Login and refresh return `access_token`, `refresh_token`, `token_type` (`bearer`) and `expires_in` in seconds. Login additionally returns `user`. Refresh and mobile logout accept a `refresh_token` string of 1–1024 characters. Successful credential issuance and mobile logout responses use `Cache-Control: no-store`.

### Access token validation

`AccessTokenService` signs tokens with HS256 and requires a signing secret of at least 32 UTF-8 bytes. Native login and refresh return 503 when the secret is missing.

The required claims are `sub` (user UUID), `sid` (session UUID), `type` (`access`), `iat` and `exp`. Validation checks the signature, required claims, token type, UUIDs and timestamps, including expiry later than issuance.

A validated JWT is not sufficient on its own. The authentication dependency loads the referenced persistent session, verifies its Mobile type, ownership, expiry and revocation state, and resolves an active user. Administrative privileges come from the current user record, not from a role claim embedded in the token.

### Refresh rotation

The refresh service resolves the submitted opaque credential, verifies the Mobile session and active account, and generates a replacement credential. The repository conditionally updates the session using its ID, type, old credential hash and active-session predicates. Exactly one successful update is required.

The transaction commits before the replacement credential is returned. Competing attempts using the same old credential cannot both rotate it successfully. The session UUID remains unchanged. Rotation does not revoke previously issued access tokens for that session; those tokens remain subject to their own expiry and persistent-session validation.

An invalid refresh credential produces 401. A lost response after a committed rotation can leave the client without the replacement credential; the old credential cannot be reused to recover it. The implementation does not provide a refresh replay grace period or token-family reuse detection.

Mobile logout uses the submitted refresh credential rather than requiring a valid access token. It conditionally revokes a matching active Mobile session without revealing whether the credential was valid. A superseded refresh credential does not revoke the newly rotated session.

## Authentication and authorization dependencies

The API distinguishes Web-only, Mobile-only and shared authentication dependencies. Shared travel and account endpoints use the current API identity, allowing either supported transport.

When an Authorization header is present, shared authentication resolves it as a Bearer credential. An invalid or malformed header does not fall back to a cookie. Without that header, the dependency resolves the Web session cookie.

Authentication failure returns 401; Bearer authentication failures include the appropriate authentication challenge. An authenticated user without administrative privileges receives 403 from administrative authorization checks.

Resource ownership remains a separate requirement. Services and repositories must scope personal records to the authenticated user, including both endpoints of Trip associations. Inaccessible records are generally represented as not found rather than disclosing another account's data. See [API design](api-design.md) and [Domain model](domain-model.md).

## Session management and account security

Both Web and native clients can inspect and revoke their own sessions through shared authenticated endpoints.

| Method | Path (relative to `/api/v1`) | Purpose |
| --- | --- | --- |
| GET | `/auth/sessions` | List unexpired, unrevoked sessions for the current user. |
| DELETE | `/auth/sessions/others` | Revoke other sessions while retaining the acting session. |
| DELETE | `/auth/sessions/{session_id}` | Revoke one other active session. |

The list returns public metadata only: ID, type, creation time, last-used time, expiry and current-session flag. The current session appears first, followed by newest creation time with an ID tie-breaker.

Revocation operations acquire a SQLite write reservation through a conditional update that revalidates the acting session without changing its business data or timestamps. The reservation remains held until the operation commits or rolls back. Single-session revocation requires an owned, active target other than the acting session. Attempts to revoke the current session return 409; missing or inaccessible targets return 404. Bulk revocation also marks expired but previously unrevoked sessions as revoked.

Password change revokes other sessions while retaining the current session. Administrative password reset and account deactivation revoke the affected user's sessions. Changing administrator privileges does not itself revoke sessions; authorization uses the current server-side role. Account deletion removes the user's sessions through cascading deletion.

See [Account management](../features/account-management.md) and [Administration](../features/administration.md) for the corresponding workflows.

## Flutter authentication lifecycle

`AppBootstrapCubit` resolves the configured server, probes its health and setup status, and selects the appropriate startup phase. Authentication begins after the server is ready and initial setup is complete.

`AuthenticationGateway` owns an `ApiClient`, authentication repositories and an `AuthCubit` for the configured server. It installs the authentication interceptor once and starts session restoration. On disposal it closes the cubit and HTTP client.

| Auth phase | Presentation |
| --- | --- |
| `initial`, `restoring` | Loading state. |
| `unauthenticated` | Login and registration flow. |
| `authenticated` | Authenticated application shell, provided a user is present. |
| `unavailable` | Retryable session restoration error. |

The authenticated subtree is keyed by user ID and session generation. Its repositories, feature cubits and authenticated theme ownership belong to that session. Navigation between the five main destinations does not create a new authentication session.

### Credential storage and restoration

Native access tokens are held in memory. Refresh credentials are persisted using `FlutterSecureTokenStorage` with a key of the form `beenaround.mobile.refresh_token.<encoded-origin>`. The encoded origin includes the scheme, host and effective port. Web does not instantiate this token storage.

Web restoration requests `/auth/me` using the browser cookie. Native restoration reads the stored refresh credential, rotates it, persists the replacement and requests `/auth/mobile/me` using the new access token. Missing credentials lead to the unauthenticated state; temporary failures lead to the unavailable state rather than being treated as invalid credentials.

Native login is accepted only after the refresh credential has been written successfully. Refresh likewise persists the replacement before publishing the new in-memory credential pair. If storage fails after server rotation, the cubit clears its in-memory credentials and enters the unavailable state.

### Server isolation and request retry

Web normally derives the API origin from the page origin; native clients use their saved server configuration. Changing server configuration replaces the gateway. Native credentials remain separately scoped to each origin; switching servers is not equivalent to revoking the previous server's session.

`AuthInterceptor` restricts authentication handling to the configured scheme, host, port and API path. Public instance, registration, login, refresh and logout requests are excluded from automatic authentication handling.

For eligible protected requests:

- Web relies on cookies and invalidates the current local session on an applicable 401; it does not perform Mobile refresh.
- Native requests attach the access token and record the session generation. An eligible 401 can trigger refresh or reuse an already replaced access token.
- A request is retried at most once. Replay is restricted to supported bodies, including JSON-compatible data and strings; streams and multipart bodies are not automatically replayed.
- Generation checks prevent obsolete request failures from invalidating a newer session. Unrelated origins cannot trigger BeenAround credential attachment or refresh.
- An applicable administrative 403 triggers identity revalidation, not a generic refresh or automatic retry of the forbidden operation.

These rules do not provide general network retry or write idempotency.

### Concurrency and identity synchronization

`AuthCubit` increments its session generation when accepting login, invalidating a session or initiating logout. Asynchronous operations check the generation before applying results. Secure-storage operations are serialized within the cubit.

Concurrent restore, refresh and logout calls share their respective in-progress futures. Identity revalidation explicitly shares a future only within the same generation. The other three future trackers are not explicitly keyed by generation; generation checks guard result application, but complete cross-generation isolation should not be assumed without dedicated regression coverage.

Local account edits can synchronize username and display name only when the expected user and generation match. Administrator status is preserved by that local update. Server identity revalidation may update administrator status after confirming that the returned user and current generation still match. Temporary revalidation failures preserve the existing authenticated state; an unauthorized result invalidates the applicable session.

### Logout and invalidation

Invalidation clears in-memory credentials immediately, removes authenticated content by entering the restoring phase and attempts secure-storage cleanup. Cleanup failure leads to the unavailable state.

Logout increments the generation, captures the refresh credential and clears in-memory tokens before requesting server revocation. Local cleanup runs even when a session repository error prevents successful server logout. The final state is unauthenticated if cleanup succeeds, or unavailable if secure-storage deletion fails. Unlike invalidation, logout does not immediately emit the restoring phase before its network operation.

Local sign-out is not proof of server-side revocation. In particular, Flutter Web cannot directly remove an HttpOnly cookie. If Web logout fails before the server revokes the session or clears the cookie, subsequent restoration may recover that session. Native logout may likewise leave a server session active if revocation fails, including a race with refresh rotation. These limitations should be considered when improving logout guarantees.

## Failure handling

| Condition | Current handling |
| --- | --- |
| Invalid login credentials | Login repository maps 401 to invalid credentials. |
| Missing HTTP response or 503 | Login/session repository maps to unavailable. |
| Other unexpected HTTP or response errors | Repository maps to unexpected failure. |
| Invalid or expired session | Authentication fails; native refresh is attempted only in eligible cases. |
| Failed secure-storage write during refresh | In-memory credentials cleared; unavailable state. |
| Failed secure-storage deletion | Unavailable state rather than confirmed local logout. |
| Stale asynchronous identity result | Discarded when user or generation no longer matches. |

The login and session repositories use their own failure enums rather than the general travel API error mapper. See [Troubleshooting](../deployment/troubleshooting.md) for operational diagnosis.

## Verification and remaining hardening

The backend test tree includes authentication, session credentials, session persistence, authentication API, CSRF, setup, registration, password change, administrative authorization and concurrent session management tests. Flutter has tests for the gateway, authentication and login cubits, session repository, secure storage, interceptor, identity synchronization and session management UI.

The presence of these tests does not establish that the current working tree passes them. Authentication changes should retain coverage for expiry and revocation, refresh rotation races, cross-origin credential isolation, storage failures, generation changes, administrative role changes and ownership checks.

Before public exposure, verify HTTPS and proxy configuration, credential-safe validation and logging, and effective login rate limiting. Rate-limit configuration fields exist, but enforcement has not been identified in the current login flow. Sensitive validation response handling exists for registration and account security routes; it should not be assumed to cover all credential-bearing endpoints. MFA and password recovery are not part of the current authentication architecture.

The fixed session lifetime, failed Web logout behavior and cross-generation operation tracking are explicit review points rather than guarantees of stronger behavior.

## Related documentation

- [Authentication and first-run setup](../features/authentication.md)
- [Security](security.md)
- [Backend architecture](backend.md)
- [Frontend architecture](frontend.md)
- [API design](api-design.md)
- [Database architecture](database.md)
- [Configuration](../deployment/configuration.md)
- [Diagrams](../diagrams/README.md)
