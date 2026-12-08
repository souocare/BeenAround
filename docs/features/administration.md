# Administration

> **Status:** User management, Server Overview, instance settings and optional public registration are implemented (M9.6–M9.8). Additional authentication abuse prevention remains deferred.

## Overview

Administrators manage the installation through three destinations in Profile: User Management, Server Overview and Instance Settings. Administration is a separate feature from personal account management and user preferences.

Administrative privileges allow account and instance management, not unrestricted access to individual travel histories. Server Overview exposes aggregate record counts rather than personal itineraries or locations.

## Authorization

The backend verifies administrator privileges independently of frontend visibility. Both Web cookie sessions and Mobile Bearer authentication are supported. Web mutations remain subject to CSRF protection. Invalid Bearer credentials must not fall back to a valid administrator cookie.

Administrative mutations revalidate the acting administrator and authentication session within the write transaction. Conditional database updates acquire the SQLite write reservation and ensure that the account is active, still has administrator privileges and owns a valid, unexpired, non-revoked session. Authorization obtained earlier in the request is not sufficient to authorize a later mutation.

`ensure_administrator_can_be_removed()` in `app/services/administrator_policy.py` centralizes the last-active-administrator rule. Its caller must hold the write reservation and supply a revalidated user. Deactivation, demotion and account deletion cannot remove the final active administrator. Inactive administrators do not satisfy this requirement.

## User management

### Listing accounts

The server supports search, status and administrator filters, and offset-based pagination. Search matches username or email case-insensitively, trims surrounding whitespace and escapes backslashes, percent signs and underscores before constructing the SQL LIKE pattern. Display names are not part of this search.

Filters combine with search and each other. Results are ordered by lowercase username and then user ID. The repository returns the matching page and the total matching count; its default limit is 25 and offset is zero. The response contract permits limits from 1 to 100 and non-negative offsets.

`AdminUsersListResponse` contains `items`, `total`, `limit` and `offset`. Each `AdminUserResponse` exposes only:

- `id`, `username`, `email`, `display_name`;
- `is_active`, `is_admin`;
- `created_at`.

Email and display name may be null. Password hashes and authentication credentials are not included.

### Creating accounts

Administrators can create ordinary or administrator accounts and choose whether the account starts active. Administrative creation is independent of the public registration policy.

| Request field | Constraint |
| --- | --- |
| `username` | 3–32 characters; lowercase ASCII letters, digits and underscores after normalization. |
| `email` | Optional; maximum 320 characters. |
| `display_name` | Optional; maximum 100 characters. |
| `password` | 12–1024 characters; whitespace preserved. |
| `is_admin` | Defaults to false. |
| `is_active` | Defaults to true. |

Unknown fields are rejected. Identity normalization and account creation are shared with other account workflows. Existing usernames and emails cannot be reused, including identities belonging to inactive accounts. Passwords are stored as Argon2id hashes. Creation does not establish an authentication session for the new account.

The shared creation service leaves transaction ownership to its caller. Identity conflicts are distinguished from unrelated persistence failures; the latter must not be reported as duplicate identities.

### Account actions

| Action | Effect |
| --- | --- |
| Activate | Allows the account to authenticate again; previously revoked sessions are not restored. |
| Deactivate | Marks the account inactive and revokes its sessions. |
| Grant administrator | Grants privileges without implicitly activating an inactive account. |
| Remove administrator | Removes privileges without revoking authentication sessions. |
| Reset password | Replaces the password and revokes the target account's sessions. Password reuse is rejected. |
| Revoke sessions | Revokes target account sessions without deleting or deactivating the account. Returns `revoked_count`. |

Status and privilege updates accept strict boolean values through dedicated request schemas. Password resets accept `new_password` with the same 12–1024 character limits. Session revocation and privilege updates support idempotent repetition.

Administrators cannot deactivate themselves, remove their own administrator privileges, reset their own password or revoke their own sessions through administrative workflows. Personal security operations belong to [Account Management](account-management.md).

Account changes and associated session revocation are transactional. A failure during revocation must roll back the corresponding deactivation or password reset. Concurrent administrative actions must preserve the last-active-administrator invariant.

## Server Overview

`GET /api/v1/admin/overview` returns a snapshot of installation diagnostics. It is not a monitoring stream or a replacement for infrastructure monitoring.

| Response section | Contents |
| --- | --- |
| `generated_at` | Time at which the snapshot was generated. |
| `application` | Name, version, environment, nullable process start time and uptime in seconds. |
| `health` | API and database connectivity status. |
| `database` | Engine, nullable size in bytes and migration diagnostics. |
| `users` | Registered, active, inactive, administrator and active-administrator counts. |
| `sessions` | Active authentication session count. |
| `travel_records` | Country visit, city visit, flight and Trip record counts. |

The users, sessions and travel-record sections may be null when diagnostics are unavailable. A missing measurement must not be interpreted as zero.

User counts include inactive accounts where applicable. Active sessions include Web and Mobile sessions belonging to active accounts, excluding expired and revoked sessions. Travel-record aggregates count stored rows across accounts independently of Trip associations. They do not represent unique countries, unique cities or completed flights only.

### Database diagnostics

Connectivity is checked with `SELECT 1`. The database health is `operational` or `unavailable`. SQLite storage size is obtained from the primary database file identified through `PRAGMA database_list`; it does not include WAL files, backups or the entire data directory. In-memory databases and unavailable file metadata produce a null size.

Migration diagnostics compare the database's current Alembic heads with the available migration heads. Both revision lists may be unavailable.

| Status | Meaning |
| --- | --- |
| `up_to_date` | Current and expected revision sets match. |
| `behind` | Current revisions form a compatible lower boundary with pending migrations. |
| `unversioned` | No current revisions are recorded, with expected revisions available. |
| `mismatch` | Current revisions are unknown to the available graph or incompatible with its expected heads. |
| `unknown` | Revision information or classification is unavailable. |

Diagnostics are read-only and do not apply migrations. The overview prefers the persisted instance name, with deployment-name fallback when instance settings cannot be read. Changing the instance name does not change the OpenAPI title.

## Instance settings

Instance settings belong to the installation, not the administrator who edits them. They are separate from deployment configuration and personal preferences.

The singleton is initialized by Alembic migration `a779c6655743`. Its defaults are the name `BeenAround`, no description and public registration disabled. Reads do not lazily create missing settings. Missing configuration produces a controlled availability failure rather than silently resetting the instance.

### API

| Method | Path | Access |
| --- | --- | --- |
| GET | `/api/v1/admin/settings` | Administrator |
| PATCH | `/api/v1/admin/settings` | Administrator |
| GET | `/api/v1/instance` | Public |
| POST | `/api/v1/auth/register` | Public, subject to registration policy |

The administrative settings response contains `instance_name`, `instance_description`, `allow_public_registration`, `created_at` and `updated_at`. Timestamps are timezone-aware.

PATCH accepts only the three editable settings. Omitted fields remain unchanged; explicit null is permitted only for the description. Unknown fields and non-boolean registration policy values are rejected.

- The name is trimmed, must contain 1–100 characters and must be a single line without control characters.
- The optional description has a maximum length of 500 characters. Line endings are normalized, surrounding whitespace is trimmed and blank descriptions become null. Newlines and tabs are permitted; other control characters are rejected.
- Public registration accepts a strict boolean.

An empty or idempotent PATCH preserves timestamps but still requires valid administrative authorization. Effective updates preserve creation time and update modification time. The service returns a persisted snapshot, not an echo of the submitted request.

## Public registration

The public instance endpoint exposes only `instance_name`, `instance_description`, `registration_enabled`, `server_version` and `api_version`. The effective registration policy requires both enabled registration and completed initial setup.

Public registration is disabled by default. When enabled, an unauthenticated visitor can create an active, non-administrator account. The request accepts username, password and optional email and display name, using the same identity and password constraints as administrative creation. Privileged and unknown fields are rejected.

Successful registration returns HTTP 201 with `id`, `username` and `display_name`. It does not establish a session or return tokens; the user returns to login. Existing authentication sessions are not replaced by registration.

| Status | Meaning |
| --- | --- |
| 403 | Registration is unavailable under the effective policy. |
| 409 | Username or email conflicts with an existing account. |
| 422 | Invalid request. |
| 503 | Registration temporarily unavailable. |

Registration responses disable caching. Sensitive validation errors are sanitized, including malformed requests and invalid passwords, rather than echoing submitted credentials. Identity conflicts do not expose database constraint details.

The service acquires the SQLite write reservation before checking effective registration policy and identity uniqueness. Account creation is coordinated with administrative settings updates and initial setup. A stale public instance response cannot authorize registration after a disabling policy update has committed. Missing configuration fails closed.

Public registration and administrative creation share account initialization but retain separate authorization workflows. Password hashing currently takes place inside the registration write transaction.

## Flutter implementation

Administration resides in `lib/features/administration`, with separate domain contracts, API repositories, Cubits and presentation components. Public instance discovery and registration belong to `lib/features/auth`.

### User Management

`UserManagementCubit` owns server-side search, filters and pagination. The page debounces search input by 350 ms. Changing search or filters resets the offset; explicit refresh can supersede an in-flight load. Previous account results are removed while loading. Pagination uses server-confirmed page information.

Add User provides identity, password, account status and administrator controls. User Details provides account and security actions with explicit confirmations. Self-targeted administrative actions are unavailable. Password reset requires password confirmation; passwords are not stored in Bloc state. The list refreshes after confirmed account changes.

### Server Overview

The overview page supports manual refresh and pull-to-refresh. A refresh failure can preserve the previous snapshot while displaying a persistent failure notice. Unavailable measurements remain distinct from zero values.

### Instance Settings

`InstanceSettingsCubit` separates the last server-confirmed snapshot from the editable draft. Saving submits only normalized changed fields. The complete response replaces the confirmed snapshot after success. Discard restores the confirmed settings without a network request.

Enabling public registration requires explicit confirmation. Confirmation applies to the specific draft and snapshot shown to the administrator; changes invalidate an obsolete confirmation. Unsaved changes require confirmation before leaving the editor. Recoverable save failures preserve the draft and confirmed settings.

### Authentication boundaries

Administrative state is scoped to the authenticated session. Cubits use request or operation generations, session generation and user identity to reject obsolete results. Logout, session replacement or loss of administrator privileges clears administrative data. Instance Settings permanently invalidates its Cubit when its owning session becomes invalid.

The authentication interceptor can trigger server-side identity revalidation. `AuthCubit.revalidateAuthenticatedIdentity()` shares concurrent requests for the same session generation, checks the returned user ID and updates administrator privileges only from a server-confirmed identity. It does not create a new session. Unauthorized revalidation invalidates the matching session; temporary failures preserve it.

Public instance discovery supplies branding and registration availability to authentication screens. Registration uses its own repository, validator and Cubit, and returns users to the existing login workflow after account creation.

## Security limitations

Public registration should remain disabled unless intentionally needed. Persistent login and registration rate limiting, per-identifier abuse protection, trusted proxy configuration, hashing concurrency controls and additional enumeration mitigation remain deferred. External abuse-prevention controls are necessary for internet-facing deployments; the current feature set should not be treated as sufficient for unrestricted public exposure.

Hashing within the SQLite registration write transaction can prolong writer contention. Any future optimization must preserve transactional policy and uniqueness revalidation.

## Automated tests

Backend coverage includes:

- `test_admin_api.py` and `test_admin_authorization.py`: authorization, account actions, session revocation, filters, pagination, rollback and concurrent administrator protection.
- `test_admin_overview_service.py` and `test_admin_overview_repository.py`: aggregate semantics, diagnostics, missing data and read-only behavior.
- `test_instance_settings_*.py`: model constraints, migration defaults, partial updates, timestamps, persistence and concurrent writes.
- `test_registration_*.py`: policy enforcement, sanitized validation, session preservation, identity conflicts and concurrent registration.
- `test_user_creation_*.py`: shared creation, password hashing, transaction ownership and identity conflicts.

Frontend tests cover administrative application state and presentation, public instance discovery, registration validation, repositories and registration state management. Relevant regression scenarios include stale responses, session changes, authorization loss, confirmation lifecycle and recoverable failures.

## Related documentation

- [Profile](profile.md)
- [Account Management](account-management.md)
- [Preferences](preferences.md)
- [Authentication](authentication.md)
