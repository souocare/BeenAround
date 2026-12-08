# ADR-0004: Authentication and Sessions

- **Status:** Accepted
- **Decision date:** Unknown (retrospective record)
- **Recorded:** 2026-11-22
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround stores private travel histories for multiple users on self-hosted installations. The server must establish identity, enforce record ownership and invalidate sessions independently of client state. Native clients can connect to different installations, making credential isolation between server origins particularly important.

Browsers and native applications have different credential storage and transport constraints. M0.4 established initial administrator setup, password verification, persistent sessions and platform-specific authentication flows. M0.5.4 subsequently hardened credential forwarding, refresh and error handling.

## Decision

Use one server-authoritative account and persistent-session model, with protected cookies for Web and short-lived access tokens with rotating refresh credentials for native Mobile. Authentication and authorization remain backend responsibilities.

### Account establishment and identity

First-run setup creates an active administrator only while no account exists. A SQLite `BEGIN IMMEDIATE` transaction protects the existence check and account creation against concurrent setup attempts. Setup does not establish a session; the administrator signs in separately.

Passwords are stored as Argon2id hashes. Credential verification, identity normalization and account status checks belong to the backend. Unknown accounts undergo dummy password verification to reduce timing differences; invalid passwords, unknown accounts and inactive accounts share the invalid-credentials response.

Authentication establishes identity, not ownership of arbitrary records. Private operations must enforce ownership separately, and administrative authorization must use the current server-side account privileges.

### Persistent sessions

Web and Mobile share the `AuthSession` model introduced in M0.4.3 by migration `5dc683645562`. Each session belongs to one user and has a transport type, credential hash, expiry and revocation state. Deleting the user cascades to their sessions.

Opaque credentials are generated from cryptographically secure randomness. Only their SHA-256 digests are persisted. Session resolution checks the expected transport, expiration, revocation and active account status.

The current implementation uses an absolute session lifetime (30 days by default), despite the configuration name `session_idle_expire_days`. Ordinary authenticated requests do not extend expiry. Mobile refresh rotates the credential without extending the session lifetime.

### Platform-specific credential transport

| Concern | Web | Native Mobile |
| --- | --- | --- |
| Request credential | Opaque session cookie | Short-lived Bearer access token |
| Client storage | Browser-managed HttpOnly cookie | Access token in memory; refresh credential in platform secure storage |
| Restoration | Resolve current cookie session | Rotate stored refresh credential and resolve current identity |
| Server validation | Persistent Web session and active account | Signed access token, persistent Mobile session and active account |

Web cookies use `SameSite=Lax`, path `/api/v1` and `Secure` outside development. Cookie-bearing unsafe requests are subject to origin-based CSRF validation. Web normally uses the page origin as its server origin.

Native access tokens are signed JWTs with a default lifetime of 15 minutes. A valid signature alone does not authorize access: the associated persistent session must remain valid. Refresh rotation conditionally replaces the old credential hash, preventing two competing requests from successfully rotating the same credential. Rotation does not independently invalidate previously issued access tokens.

Shared API endpoints accept either transport. An invalid or malformed Authorization header must not fall back to cookie authentication.

### Client lifecycle and server isolation

`AppBootstrapCubit` handles server configuration and readiness separately from authentication. `AuthenticationGateway` owns the API client and `AuthCubit` for the configured server. Authenticated feature state belongs to the current user and session generation.

Native refresh storage is keyed by server origin. Automatic Bearer attachment and authentication retry are restricted to the configured API origin and path. External requests and their failures must not trigger credential forwarding or refresh.

Refresh is centralized rather than implemented by individual features. Concurrent refresh requests share an in-progress operation; eligible failed requests can be replayed at most once. Non-replayable request bodies are excluded. Generation checks protect against obsolete asynchronous results, and native login and refresh publish credentials only after successful secure-storage persistence.

Local sign-out and server revocation are distinct operations. Local credentials must be discarded even if remote revocation fails; storage cleanup failures must be surfaced rather than reported as successful sign-out.

## Subsequent implementation (M9)

The account and administration features extend the original session model without introducing another identity system.

- Users can inspect active sessions and revoke other sessions. Password change revokes other sessions while retaining the acting session.
- Administrative account deactivation and password reset revoke the affected user's sessions. Role changes are enforced through current account privileges rather than token claims.
- Administrative mutations revalidate the acting session and privileges within the write transaction. The last active administrator cannot be removed through deactivation, demotion or account deletion.
- Public registration is controlled by instance policy and is separate from first-run setup. Registration and administrative account creation do not establish sessions for the new account.
- Account deletion removes the user's persistent sessions through cascading deletion.

## Rationale

Persistent sessions make revocation and account status effective independently of token lifetime or locally cached login state. Platform-specific transports avoid forcing browser credential handling onto native clients or exposing Web session credentials to ordinary application JavaScript.

Origin-scoped storage and request handling reduce credential leakage between self-hosted installations. Centralizing restoration, refresh and invalidation avoids duplicating security-sensitive behavior across features.

## Alternatives

The historical record establishes the selected design but does not reliably identify every alternative evaluated at the time. These are retrospective comparisons.

| Approach | Trade-off |
| --- | --- |
| Cookies on every platform | Requires a different native credential storage and restoration model. |
| Bearer tokens on every platform | Moves more credential handling into Web application code. |
| Stateless tokens without persistent sessions | Makes immediate server-side session revocation more difficult. |
| Feature-specific authentication | Duplicates refresh, credential scoping and invalidation logic. |

## Consequences

The application has a common identity and revocation authority across platforms, at the cost of maintaining two transport contracts and persistent session storage. Cookie authentication requires deployment-aware CSRF and HTTPS configuration. Native refresh rotation introduces storage and concurrency failure modes, including loss of a replacement credential after a committed rotation.

Generation checks and shared operation futures reduce client races but do not establish complete cross-generation isolation. Failed Web logout may leave a valid HttpOnly cookie, and failed native logout may leave an active server session. These are implementation limitations, not changes to the accepted architecture.

Effective login rate limiting, MFA, password recovery and audit logging remain separate hardening concerns. This decision does not certify deployment security or guarantee that every credential-bearing endpoint sanitizes validation errors.

## Verification

Changes affecting this decision require regression coverage for setup concurrency, password verification, ownership, cookie and CSRF policy, expiry and revocation, refresh rotation, concurrent refresh, secure-storage failures, invalid Bearer precedence, origin and API-path isolation, replay restrictions, administrative privilege changes and logout/login/server-switch races.

The current implementation and its remaining hardening concerns are described in the authentication and security architecture documents. Deployment verification and automated regression tests remain necessary independently of this ADR.

## Related documentation

- [ADR-0001: Independent Travel Records](0001-independent-travel-records.md)
- [Authentication architecture](../architecture/authentication.md)
- [Security](../architecture/security.md)
- [API design](../architecture/api-design.md)
- [Authentication and first-run setup](../features/authentication.md)
- [Account management](../features/account-management.md)
- [Administration](../features/administration.md)
- [Configuration](../deployment/configuration.md)
