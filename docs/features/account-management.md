# Account Management

> **Status:** Personal information, password changes and active session management are implemented (M9.2 and M9.3).

## Overview

Authenticated users can review and edit their account information, change their password and revoke other Web or Mobile sessions. These operations are available through Profile and are independent of travel records and Trips.

Account creation and authentication are covered in [Authentication](authentication.md). Administrative operations, personal data portability and permanent account deletion belong to separate workflows.

## Current functionality

| Profile section | Action | Behavior |
| --- | --- | --- |
| Account | Personal Information | View and edit username, display name and email. |
| Security | Change Password | Verify the current password, replace it and revoke other sessions. |
| Security | Active Sessions | Review active sessions and revoke one or all other sessions. |
| Profile | Sign Out | End the current session through the authentication flow. |

## Personal information

The Personal Information page initially presents account details in read-only form. Edit Information opens an editor with Save and Cancel actions. Only modified fields are submitted. Optional fields can be cleared, and saving is disabled when there are no changes.

### Account fields

| Field | Type | Rules |
| --- | --- | --- |
| `id` | UUID | Stable account identifier; read-only. |
| `username` | String | Required, unique, 3–32 characters after normalization; lowercase ASCII letters, digits and underscores. |
| `display_name` | String or null | Optional, maximum 100 characters. |
| `email` | String or null | Optional, maximum 320 characters; normalized and validated by the backend, unique when present. |
| `is_admin` | Boolean | Read-only in personal account management. |

The account response contains these five fields. Password hashes and session credentials are excluded. The effective display name falls back to the username when the display name is null or blank.

Changing a username or email does not change the account UUID or transfer ownership of existing records. Updated login identifiers can be used for subsequent authentication.

### Partial updates

`AccountUpdateRequest` rejects unknown fields and distinguishes omitted fields from explicit null values. An omitted field remains unchanged. Explicit null clears an optional field but is invalid for username.

For example, the following PATCH changes the display name and removes the email without modifying the username:

```json
{
  "display_name": "Alex Morgan",
  "email": null
}
```

The backend applies shared identity normalization functions from `app/schemas/identity_fields.py`. The frontend validates input for immediate feedback, but server validation remains authoritative.

`update_account()` uses `model_dump(exclude_unset=True)` and skips unchanged values. Empty or unchanged updates return the existing user without committing a write. Changed values are committed and the user is refreshed before returning the response.

Database uniqueness constraints are authoritative. Recognized username and email integrity conflicts are translated into `AccountConflictError` after rollback; unrelated integrity failures are not disguised as identity conflicts. The editor associates conflict messages with the submitted field values so that changing a rejected value removes the corresponding message.

## Password management

Change Password is a separate operation from editing personal information. The form contains the current password, new password and confirmation, with visibility controls and validation. Confirmation is a frontend field and is not sent to the API.

| Request field | Validation |
| --- | --- |
| `current_password` | 1–1024 characters. |
| `new_password` | 12–1024 characters. |

Both fields use `SecretStr` in the backend schema. Unknown request fields are rejected. Password whitespace is preserved; passwords are not trimmed or normalized.

The backend verifies the current password against the stored hash and rejects a new password that matches it. Password hashing uses the existing authentication security infrastructure. Passwords are not part of the account response or Cubit state.

### Transaction and concurrent changes

`change_password()` performs the password update and session revocation in one transaction:

1. Verify that the acting session belongs to the user.
2. Verify the current password and reject password reuse.
3. Hash the new password.
4. Execute a conditional update matching the user ID, original password hash and active account status. This acquires SQLite's write reservation and prevents a stale concurrent password change from overwriting a newer one.
5. Refresh the acting session under the write reservation and verify ownership, revocation status and expiration.
6. Revoke all other non-revoked sessions belonging to the user.
7. Commit the transaction and refresh the user.

If the conditional update affects no matching user, the operation reports an incorrect or outdated current password. Any exception before commit rolls back both the password change and session revocation.

The current session remains valid. Other Web and Mobile sessions are revoked, including any expired sessions that had not already been marked revoked. Existing access tokens cannot restore a revoked Mobile session.

### Presentation

The form prevents duplicate submissions and disables editing during submission. A successful response replaces the form with a confirmation explaining that other sessions were signed out. Done returns to Profile. Password controllers are cleared on success or authentication reset and cleared and disposed of when the form is destroyed.

## Active sessions

Active Sessions displays the authenticated user's Web and Mobile sessions. An active session is one whose `revoked_at` is null and whose `expires_at` is later than the current time.

The current session is listed first. Remaining sessions are ordered by creation time descending, with the string representation of the session UUID as an ascending tie-breaker.

### Session metadata

| Field | Meaning |
| --- | --- |
| `id` | Session UUID. |
| `session_type` | `web` or `mobile`. |
| `created_at` | Session creation timestamp. |
| `last_used_at` | Last recorded activity timestamp, or null. |
| `expires_at` | Session expiration timestamp. |
| `is_current` | Whether the session authenticated this request. |

The list response wraps these records in a `sessions` array. It does not expose credential hashes, refresh tokens or other users' sessions. Flutter parses timestamps into UTC values. Last recorded activity is not a real-time online indicator.

### Revocation

Users can revoke an individual other session or all other sessions after confirmation. The current session cannot be revoked through these actions; Sign Out is the intended user-facing action for ending it.

Individual revocation targets an active session owned by the authenticated user. An unknown, expired, revoked or foreign session is reported as unavailable rather than disclosing ownership. A request targeting the current session returns a conflict.

Bulk revocation preserves the current session and is idempotent. Although the UI lists only active sessions, the repository's bulk update matches every other non-revoked session owned by the user, including expired ones. Repeating the operation succeeds even if no sessions remain to revoke.

Both revocation services validate the acting session within the write transaction before modifying target sessions. Repository operations do not commit independently. The service commits on success and rolls back on failure.

Remote revocation takes effect on subsequent authenticated API activity. It does not send a real-time notification to the revoked client. Web authentication invalidation and Mobile refresh handling are described in [Authentication](authentication.md).

## REST API

All paths below are relative to `/api/v1`. Authentication is required for every operation.

| Method | Path | Success | Response |
| --- | --- | --- | --- |
| GET | `/account/me` | 200 | `AccountResponse` |
| PATCH | `/account/me` | 200 | `AccountResponse` |
| POST | `/account/me/change-password` | 204 | No body |
| GET | `/auth/sessions` | 200 | `AuthSessionsResponse` |
| DELETE | `/auth/sessions/others` | 204 | No body |
| DELETE | `/auth/sessions/{session_id}` | 204 | No body |

Account retrieval and update use `CurrentApiUser`. Password changes and session management use `CurrentApiAuthentication` to obtain both the authenticated user and the acting session. No operation accepts a target user ID from the client.

Account retrieval, successful account updates and session listings set `Cache-Control: no-store`. The password endpoint also sets this header on its success response and explicitly handled security errors. The password endpoint uses `AccountSecurityRoute` for sensitive request handling.

### Error responses

| Status | Operation | Meaning |
| --- | --- | --- |
| 400 | Password change | Current password is incorrect or outdated. |
| 401 | Authenticated operations | Authentication is missing or invalid; includes invalid acting sessions for security operations. |
| 403 | Web mutations | Request rejected by origin/CSRF protection where applicable. |
| 404 | Individual revocation | Target session not found or unavailable to the user. |
| 409 | Account update | Username or email uniqueness conflict. |
| 409 | Individual revocation | Attempt to revoke the current session. |
| 422 | Account update, password change, session ID validation | Invalid request; password reuse also returns 422. |

Known account conflict details are `Username is already in use.` and `Email is already in use.`. Password reuse returns `New password must differ from the current password.`. Current-session revocation returns `Use Sign Out to end the current session.`.

## Backend architecture

| Component | Responsibility |
| --- | --- |
| `app/api/account.py` | Personal account and password endpoints. |
| `app/api/auth.py` | Active session listing and revocation endpoints. |
| `app/schemas/account.py` | Account response, partial update and password request contracts. |
| `app/schemas/auth.py` | Public session metadata and list response. |
| `app/services/account.py` | Account updates, transaction handling and identity conflicts. |
| `app/services/password_change.py` | Password verification, conditional update and atomic revocation. |
| `app/services/account_security.py` | Shared invalid-current-password error. |
| `app/services/auth_sessions.py` | Session lifecycle, ordering and authorized revocation. |
| `app/repositories/auth_sessions.py` | Session queries and conditional persistence operations. |
| `app/repositories/user_identity.py` | Recognition of identity uniqueness conflicts. |

### Persistence

The `users` table stores a UUID, username, optional email and display name, password hash, active status, administrator status and timestamps. Unique indexes enforce username and email uniqueness.

The `auth_sessions` table stores a UUID, indexed user foreign key, session type, unique indexed credential hash, expiration, last recorded use, revocation timestamp and inherited timestamps. The user foreign key uses `ON DELETE CASCADE`. Session type is constrained to Web or Mobile. Revocation records a timestamp rather than deleting the session row.

Credential rotation uses a conditional update matching the Mobile session, previous credential hash and active-session predicates. A revoked or expired session cannot rotate its credential. This is important when password changes or remote revocation race with Mobile refresh requests.

## Frontend architecture

Account and session management are separate Flutter features. Profile delegates navigation to them rather than owning their state.

| Layer | Account | Sessions |
| --- | --- | --- |
| Domain | `Account`, `AccountUpdate`, `AccountFieldUpdate`, `AccountRepository` | `AuthSession`, `SessionsRepository`, `SessionsFailure` |
| Data | `ApiAccountRepository` | `ApiSessionsRepository` |
| Application | `AccountCubit`, `ChangePasswordCubit` and their states | `SessionsCubit`, `SessionsState` |
| Presentation | Personal Information and Change Password pages and forms | Active Sessions page, session cards and confirmation dialogs |

Both API repositories use the shared `ApiClient`. `AccountFieldUpdate` represents unchanged, set and clear operations explicitly; serialization omits unchanged fields and rejects clearing the username. `ApiSessionsRepository` validates the list envelope and encodes individual session IDs in request paths.

### State management

`AccountCubit` retains the last loaded account during loading and recoverable failures. It rejects a response whose account ID differs from the initiating user. A successful PATCH updates the authenticated identity before emitting the confirmed account state.

`ChangePasswordCubit` tracks submission, success and failure without storing password values in state. Its reset revision allows presentation code to discard local credentials when authentication changes.

`SessionsCubit` retains session data during loading and recoverable failures. It rejects revocation requests for unknown or current sessions before calling the repository. Revocation is allowed only in the ready state, with no operation already running. Bulk revocation is skipped locally when there are no other sessions.

After a successful individual revocation, the Cubit removes the target from its local list. After successful bulk revocation, it retains only the current session. Neither action automatically reloads the list. Failed actions preserve the list and expose a separate action failure; the user can refresh to reconcile it with the server.

## Authenticated identity synchronization

The authenticated identity is owned by `AuthCubit`, not by the account editor or Profile. The update flow is:

```text
PATCH /account/me
  -> AccountCubit
  -> AuthCubit.updateAuthenticatedIdentity()
  -> AuthenticationGateway
  -> AuthenticatedAppShell
  -> ProfileHeader
```

`updateAuthenticatedIdentity()` checks the expected session generation, authenticated state and user ID. It updates username and display name using the server-confirmed response, preserves the existing administrator flag and avoids redundant emissions. It does not rotate credentials, increment the session generation or issue an additional identity request.

The authenticated shell retains its selected destination and session-scoped dependencies during this identity update. Email remains part of the private account model rather than `AuthenticatedUser`.

`revalidateAuthenticatedIdentity()` is a separate server-backed operation. It can synchronize administrator privileges because it retrieves the complete authenticated identity from the backend. Concurrent revalidations share a request only within the same session generation. Results for another user or obsolete generation are discarded. Confirmed unauthorized responses invalidate the matching session; temporary failures preserve it.

## Session-aware navigation and asynchronous operations

The navigation helpers `openPersonalInformation()`, `openChangePassword()` and `openActiveSessions()` require an authenticated state and capture the current session generation. Each creates a route-scoped Cubit and listens for authentication changes. When the generation changes or authentication is lost, the helper removes its exact route rather than popping an unrelated route from the navigator.

The three Cubits subscribe to authentication state and clear or reset their data when authentication changes. They guard asynchronous responses using the request generation, session generation, authenticated user ID and Cubit lifecycle. Operations already in progress are not duplicated. Closing a Cubit invalidates pending responses and cancels its authentication subscription.

Session revocation confirmation also checks authentication changes before returning a positive result. Logging in again as the same user does not make an old request valid: it belongs to a different session generation.

## Error handling

`ApiAccountRepository` maps HTTP 400 to incorrect password, 401 to unauthorized, 409 to conflict, 422 to validation and 503 or missing HTTP responses to unavailable. Known conflict details identify the username or email field. Other responses map to unexpected failure.

`ApiSessionsRepository` maps 401 to unauthorized, 404 to not found, 409 to current-session conflict and 503 or missing HTTP responses to unavailable. Unexpected responses and malformed list payloads are handled as failures.

The UI provides loading and retry states, field-level conflict feedback and action-specific feedback. A failed account update does not replace the authenticated identity. A failed revocation does not remove sessions from the local list. These behaviors do not guarantee that a request interrupted by a network failure was never committed; a subsequent reload can reconcile the displayed state.

## Security and privacy

- Personal account and session information is scoped to the authenticated user.
- Personal account updates cannot modify administrator status or account activation.
- Password changes and session revocations preserve the acting session and enforce ownership on the backend.
- Password replacement and revocation share a transaction; concurrent security operations cannot rely solely on an earlier authentication check.
- Passwords are not normalized or retained in global application state. Sensitive request handling belongs to the backend security layer.
- Web mutations remain subject to origin/CSRF protection. Mobile authentication uses the existing Bearer-token flow.
- Authentication-generation checks prevent stale frontend operations from exposing data or changing the identity of a later session.

See [Security Architecture](../architecture/security.md) and [Authentication Architecture](../architecture/authentication.md) for shared security policies.

## Testing

Backend coverage is organized around API contracts, schemas, services, repositories and concurrency tests.

| Test files | Coverage |
| --- | --- |
| `test_account_api.py`, `test_account_schemas.py`, `test_account_service.py` | Account retrieval, partial updates, validation, uniqueness, password changes and session preservation. |
| `test_account_concurrency.py`, `test_user_identity_repository.py` | Identity conflicts and transaction recovery. |
| `test_password_change_service.py`, `test_password_change_concurrency.py` | Incorrect passwords, reuse, invalid acting sessions, stale concurrent changes, refresh races and rollback. |
| `test_auth_api.py`, `test_auth_sessions.py` | Session metadata, ownership, expiration, ordering, revocation, idempotency, origin protection and credential rotation. |
| `test_session_management_concurrency.py` | Revoked acting sessions and rollback on revocation failure. |

Flutter tests under `test/features/account/` cover domain serialization, repository contracts, Cubit behavior, identity synchronization, personal information editing, password submission and session-aware navigation. Tests under `test/features/sessions/` cover repository contracts, session state, Active Sessions presentation and navigation. Authentication integration tests cover session invalidation and identity propagation.

## Known limitations

- Session metadata identifies Web or Mobile sessions, not individual device models, IP locations or device fingerprints.
- Remote revocation is detected on subsequent authenticated activity rather than through real-time notifications.
- Email verification, email-based account recovery and multi-factor authentication are not implemented. Administrative password reset is a separate operation.
- Uploaded avatars and public profiles are outside the current account-management scope.

## Implementation references

- `backend/app/api/account.py`
- `backend/app/api/auth.py`
- `backend/app/models/user.py`
- `backend/app/models/auth_session.py`
- `backend/app/services/account.py`
- `backend/app/services/password_change.py`
- `backend/app/services/auth_sessions.py`
- `backend/app/repositories/auth_sessions.py`
- `frontend/lib/features/account/`
- `frontend/lib/features/sessions/`
- `frontend/lib/features/auth/application/auth_cubit.dart`

Related documentation:

- [Profile](profile.md)
- [Authentication](authentication.md)
- [Authentication Architecture](../architecture/authentication.md)
- [Security Architecture](../architecture/security.md)
- [Frontend Architecture](../architecture/frontend.md)

## Diagrams

Password change and session revocation transactions, authenticated identity synchronization and session-aware navigation are candidates for future Draw.io diagrams.
