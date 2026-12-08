# Privacy and Legal

BeenAround stores personal travel history on the user's chosen server. Travel records are private by default, and using the application does not require an account with the BeenAround project or a central travel history service.

This document describes the application's privacy boundaries, permanent account deletion and the presentation of legal information. The bundled legal documents remain the reference for the policies communicated to users.

## Privacy model

BeenAround separates personal records from shared geographic and aviation catalogs. Authentication establishes the account under which personal operations are performed. Portable record identifiers do not grant access to another account.

Personal information includes account details, authentication information, country and city visits, flights, trips, residences, wishlist destinations, notes and preferences. Statistics and maps present the user's travel history rather than continuously tracking their physical location.

The standard application does not include advertising or behavioural tracking features. Its core maps use locally available geographic data without requiring an external map tile service. External websites and infrastructure introduced by an instance operator have their own privacy boundaries.

Application-level isolation does not prevent an operator with access to the underlying database, host or backups from accessing personal information. Users should connect only to servers they trust.

## Personal data control

Users can manage their account information, edit or remove travel records, change preferences and manage active authentication sessions. Profile also provides native JSON export and import.

- [Account management](account-management.md) describes identity, password and session management.
- [Personal data export](personal-data-export.md) describes the portable document and its ownership boundaries.
- [Personal data import](personal-data-import.md) describes preview-based, non-destructive restoration.
- [Preferences](preferences.md) describes personal settings and continent assignments.

Exports are independent copies of personal information. Once delivered, their storage and subsequent distribution are outside the application's control.

## Permanent account deletion

Account deletion is available under **Profile > Data > Delete Account**. It removes the authenticated account and its owned records from the active database. It is not account deactivation and has no application-level undo operation.

### Deletion scope

| Data | Behaviour |
| --- | --- |
| Account and profile | User row removed |
| Country and city visits | Owned records removed |
| Flights | Owned records removed |
| Trips | Owned records and dependent associations removed |
| Residences | Owned records removed |
| Wishlist | Owned entries removed |
| Preferences | User preferences and continent overrides removed |
| Authentication sessions | All sessions belonging to the account removed |
| Shared catalogs | Preserved |
| Other accounts | Preserved |

The models declare `ON DELETE CASCADE` on the user foreign keys for all six personal record types, authentication sessions, preferences and continent overrides. Trip association tables cascade from both endpoints. The optional city-to-country visit relationship instead uses `ON DELETE SET NULL`, allowing an independently deleted country visit to leave its city visits intact.

Deleting an account relies on database-enforced foreign keys rather than a sequence of independently committed collection deletions. Foreign key enforcement must remain enabled in SQLite. New user-owned models must be reviewed against this deletion contract.

## Backend implementation

The account security router delegates deletion to `app/services/account_deletion.py`. The service uses the request's database session and owns the commit or rollback. Unlike the dedicated `sqlite_write_session` helper used by personal import, deletion acquires its write reservation through a conditional authentication-session update.

### Authentication and transaction boundary

The deletion service performs the following sequence:

1. Capture the authenticated user and session identifiers and verify that the session belongs to that user.
2. Verify the supplied current password against the initially loaded password hash before acquiring the write reservation.
3. Call `AuthSessionRepository.ensure_active_for_management` to conditionally validate the session and acquire the SQLite write reservation. Reject the operation if the session is no longer eligible.
4. Expire loaded ORM state and reload the user and authentication session.
5. Recheck session ownership, revocation and expiry, account activation and the original password hash. A concurrent password change invalidates the earlier password verification.
6. Apply the shared administrator policy and check affected personal relationships for cross-account inconsistencies.
7. Delete the user and commit the transaction.

Any exception rolls back the transaction. Password verification is deliberately performed before reserving the writer, while the subsequent checks prevent stale authentication and account state from authorizing deletion.

### Cross-account integrity protection

`app/repositories/account_deletion.py` checks for inconsistent relationships before the user row is deleted. This matters because a foreign key can refer to an existing record without necessarily establishing that both records have the same owner.

The integrity check covers:

- City visits linked to country visits.
- Trip associations with country visits.
- Trip associations with city visits.
- Trip associations with flights.

Each query compares the owners of the two endpoints and considers relationships involving the account being deleted on either side. The repository combines existence checks into a scalar query rather than loading personal collections into memory.

If an affected relationship crosses an ownership boundary, deletion raises `AccountDeletionIntegrityError` and rolls back. Inconsistencies involving only unrelated accounts do not block deletion. This check prevents cascading association removal or nullification from modifying another user's history through an inconsistent relationship.

### Administrator protection

`app/services/administrator_policy.py` centralizes the requirement that the instance retain at least one active administrator. An active administrator cannot be removed when the active administrator count is one or less. The same policy applies to deactivation and removal of administrator privileges.

The policy requires a revalidated user and a held write reservation. Concurrent deletion requests therefore cannot both rely on the same outdated administrator count. An administrator who wishes to delete their account must first ensure another active administrator exists.

## API contract

`DELETE /api/v1/account/me`

The endpoint uses `CurrentApiAuthentication` to identify both the user and the current authentication session. It does not accept a target user identifier. Existing authentication and CSRF protections apply.

Request body:

```json
{
  "current_password": "<current password>"
}
```

`AccountDeletionRequest` requires a `SecretStr` between 1 and 1024 characters, forbids extra fields and configures Pydantic to hide input in errors. Password verification remains a server-side responsibility; the frontend confirmation dialog is not an authorization mechanism.

| Status | Meaning |
| --- | --- |
| `204 No Content` | Deletion committed successfully |
| `400 Bad Request` | Current password incorrect or changed since verification |
| `401 Unauthorized` | Authentication required or account/session no longer valid |
| `403 Forbidden` | Request rejected by security controls |
| `409 Conflict` | Last active administrator cannot be deleted |
| `422 Unprocessable Entity` | Invalid request body |
| `500 Internal Server Error` | Deletion integrity or database constraint failure |
| `503 Service Unavailable` | Database operation temporarily unavailable |

The administrator conflict returns the detail `The last active administrator cannot be deleted.` Integrity and operational failures return generic messages rather than internal database details.

The successful response and errors explicitly handled by the deletion endpoint include `Cache-Control: no-store`. On successful web-session deletion, the response also clears the web session cookie. Removing the account's authentication-session rows invalidates its server-side credentials across devices; it does not remotely erase local files on those devices.

## Flutter implementation

Deletion belongs to the account feature and uses the existing `AccountRepository` contract. The legal feature is separate because its documents do not depend on an authenticated account.

| Component | Responsibility |
| --- | --- |
| `ApiAccountRepository` | Send deletion request and map HTTP outcomes |
| `DeleteAccountCubit` | Coordinate submission and authentication lifecycle |
| `DeleteAccountState` | Represent initial, submitting, failure and invalidated phases |
| `DeleteAccountPage` | Explain deletion, collect password and confirm intent |
| `openDeleteAccount` | Open and remove the session-bound route |

### User workflow

The deletion page lists affected data, explains irreversibility and provides an export shortcut before deletion. A separate retention notice explains that backups and downloaded exports may survive account deletion.

The user enters their current password and selects **Delete My Account**. The page validates the input and opens an adaptive confirmation dialog with Cancel and Delete Account actions. Tapping outside the dialog does not dismiss it. The user must explicitly confirm before the request is submitted.

The password is obscured by default, with an optional visibility toggle. Suggestions and autocorrection are disabled. The controller is cleared before submission, before opening export, on session invalidation and on disposal. These measures reduce unnecessary retention in UI state but are not a guarantee of secure memory erasure.

While submitting, the page disables conflicting actions, displays progress and prevents ordinary back navigation. Session invalidation can still remove the route. Confirmation and export navigation are also guarded against overlapping actions.

### HTTP outcomes

The repository sends a DELETE request to `account/me` with the current password in its JSON body. Only a `204` response is treated as confirmed success.

The repository maps incorrect passwords, unauthorized and forbidden requests, validation failures and the specific last-administrator conflict to typed failures. The administrator conflict currently depends on matching the server's detail string. Other conflicts are unexpected failures.

A connection timeout maps to unavailable. Missing responses, server errors (including `503`), unexpected successful status codes and otherwise unclassified exceptions can produce an uncertain outcome. This distinction avoids presenting a lost response as proof that deletion did not commit.

### Session lifecycle and uncertain outcomes

The cubit captures the original user ID and authentication generation. It prevents duplicate submissions and checks that the original authenticated session remains current.

On confirmed success, it invalidates that authentication generation, even if the deletion page was disposed while the request was pending. A late response cannot invalidate a subsequent login through this generation-bound operation.

For an uncertain outcome, the cubit requests revalidation of the original authenticated identity when the generation still matches. If the session is no longer valid, the workflow is invalidated rather than displaying a failure against a deleted or changed account. Otherwise, the user receives a message explaining that deletion was not confirmed and that account status should be checked before retrying.

The navigation helper listens to authentication changes and removes the exact deletion route when its owning session becomes invalid. The page also clears its password controller and schedules removal of its confirmation dialog. Subscriptions are cancelled when their owning components close.

## Legal documents

Legal information is bundled with the frontend rather than fetched from the connected server. The privacy policy and terms supplied with this implementation are dated December 2, 2026.

| Document | Asset |
| --- | --- |
| Privacy Policy | `assets/legal/privacy_policy.md` |
| Terms of Use | `assets/legal/terms_of_use.md` |
| Data Sources & Attributions | `assets/legal/data_attributions.md` |
| Manrope Font License | `assets/fonts/manrope/OFL.txt` |

`LegalDocument` defines the document title, asset path and rendering format. `LegalDocumentPage` loads the asset through `rootBundle`, renders Markdown with `flutter_markdown_plus` or displays plain text, and provides loading, failure and retry states. Content is selectable and constrained to a readable width.

The documents do not require a connection to the BeenAround API. External links open only when selected, using `url_launcher` in external-application mode. The viewer permits HTTP and HTTPS links with a host and mailto links with a non-empty path. Other schemes are ignored. Link-launch failures are reported through a snackbar.

### Entry points

Privacy Policy and Terms of Use are available before authentication through `LegalLinks` on server setup, login and registration pages. Each screen can disable the links while its workflow is busy. Authenticated users can access the documents from Profile's About section.

The Licenses & Attributions page provides the project MIT license through an external repository link, the bundled data attribution document, the Manrope font license and Flutter's Open Source Licenses page for registered software notices.

Displaying legal documents is not the same as recording acceptance. The presentation components do not implement a versioned consent or acceptance ledger.

## Data sources and licensing

The bundled attribution document identifies the following sources and licenses:

| Source | Dataset or purpose | License stated in the application |
| --- | --- | --- |
| Natural Earth | 1:10m Admin 0 Map Units; 1:110m Admin 0 Countries | Public Domain |
| GeoNames | cities1000 | CC BY 4.0 |
| OurAirports | Airport reference catalog | Public Domain |
| AviationShop | Airline Codes | CC0 1.0 Universal |
| MapLibre | Interactive map rendering | Open-source software; data licenses remain separate |
| Manrope | Application font | SIL Open Font License 1.1 |

BeenAround source code is identified as MIT-licensed. Third-party software and datasets retain their respective licenses. The attribution document records adaptations made to the geographic and aviation data. It should be updated when a source, dataset or license changes.

Geographic boundaries and classifications serve travel tracking and visualization. Reference information may be incomplete or outdated and is not intended for operational navigation or safety-critical flight planning.

## Self-hosted operator responsibilities

The project distributes software; the connected server's operator manages the installation and the personal information stored there. The bundled privacy policy directs server-specific data requests to that operator.

Operators should protect database files, authentication secrets, logs and backups; maintain access controls and software updates; configure HTTPS for internet-facing connections; and establish retention and recovery procedures appropriate to their installation. Additional proxies, monitoring systems and external services may introduce processing beyond the standard application.

Account deletion removes records from the active database, not historical backups, infrastructure logs or previously exported files. Backup restoration can reintroduce deleted records and must be considered when defining retention and recovery procedures.

The application provides mechanisms for access, correction, portability and deletion. These features do not independently establish compliance with the GDPR or other applicable privacy legislation. Legal obligations depend on the operator, deployment and processing activities.

## Testing

Backend coverage identified in `tests/test_account_api.py` includes owned-data deletion and preservation of other users, mobile credential invalidation, incorrect passwords, last-administrator protection, authentication and CSRF, sensitive validation input, rollback on database failure and cross-user relationship rejection.

`tests/test_account_deletion_concurrency.py` uses two independent sessions against a file-backed SQLite database. Two active administrators attempt deletion concurrently. The test asserts that one succeeds, the other is blocked, and one active administrator and its authentication session remain.

Model-level tests cover user deletion cascades for several personal collections and preferences, alongside independent record and association deletion behaviour.

Frontend regression coverage identified in `test/core/network/auth_interceptor_test.dart` checks preservation of the administrator conflict and uncertain outcome after authentication refresh. Profile component coverage includes the Delete Account label. Dedicated deletion cubit, deletion page and legal document viewer tests remain useful additions; the existing account repository fakes alone do not exercise deletion behaviour.

## Limitations

- Permanent deletion is logical removal from the active database, not certified physical erasure of SQLite pages, journals, storage media or historical copies.
- Session invalidation prevents subsequent authorized access but does not guarantee immediate remote removal of data already displayed or downloaded on another device.
- A lost response can leave the client uncertain whether a deletion committed. Identity revalidation helps resolve session state but is not a separate deletion receipt.
- The current workflow does not provide an account recovery period or undo operation.
- The last active administrator cannot use self-deletion until another active administrator exists.
- Bundled legal documents reflect the installed frontend version. They are not dynamically synchronized with the latest published repository version.
- Future shared trips or new user-owned entities require an explicit review of ownership, deletion and retention rules before introduction.
