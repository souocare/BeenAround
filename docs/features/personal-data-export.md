# Personal Data Export

> **Status:** Native JSON export is implemented (M9.9), including portable record identities introduced for native import in M9.10. Final cross-platform delivery verification remains pending.

## Overview

Authenticated users can download their travel history and preferences from Profile → Data → Export My Data → Export JSON. Export is available to regular users and administrators alike. It does not require database access or administrator assistance.

A personal export is a portable snapshot, not an instance backup or an authentication account backup. It contains the user's records, their relationships and the catalog entries needed to interpret them. It does not contain account identity information, password hashes, authentication credentials, sessions, administrator privileges, instance settings or other users' travel records.

The document is not encrypted. Users should treat it as sensitive personal information, particularly when sharing it or storing it outside BeenAround.

## API contract

`GET /api/v1/account/export` generates a complete export for the authenticated account. The endpoint uses `CurrentApiUser` and derives the owner from that identity. There is no target-user parameter or administrative export variant.

| Status | Meaning |
| --- | --- |
| 200 | Complete JSON document. |
| 401 | Authentication required. |
| 500 | Export could not be generated because of inconsistent record relationships or missing required references. |
| 503 | Export temporarily unavailable due to a database operational error. |

Successful responses include:

- `Content-Type: application/json`;
- `Cache-Control: no-store`;
- `Content-Disposition: attachment; filename="beenaround-export-YYYY-MM-DD.json"`;
- `X-Content-Type-Options: nosniff`.

The filename uses the UTC date of `exported_at`. Handled integrity and operational errors return generic messages and `Cache-Control: no-store`, without exposing internal relationship details.

## Document format

The versioned contract is defined in `app/schemas/personal_export.py`. Its format identifier is `beenaround.personal-export` and its current schema version is `1`. The export format version is independent of the application version, API version and Alembic revision.

| Top-level field | Meaning |
| --- | --- |
| `format` | Literal `beenaround.personal-export`. |
| `schema_version` | Literal integer `1`. |
| `exported_at` | UTC generation timestamp. |
| `reference_data` | Required subset of geographical and aviation catalogs. |
| `data` | Personal records, associations and preferences. |

Export models explicitly declare permitted fields, forbid extra fields and non-finite floating-point values, and prevent model attribute reassignment. Empty collections and nullable fields remain represented in the document. Persisted naive timestamps are interpreted as UTC; aware timestamps are converted to UTC.

### Personal records

Every record in the six collections below contains `id`, `created_at` and `updated_at`. The exported ID is a portable UUID rather than an exposed internal primary key.

| Collection under `data` | Additional fields |
| --- | --- |
| `country_visits` | `country_code`, `started_on`, `ended_on`, `started_on_precision`, `ended_on_precision`. |
| `city_visits` | `city_id`, nullable `country_visit_id`, `started_on`, `ended_on`, `started_on_precision`, `ended_on_precision`. |
| `flights` | `departure_airport_id`, `arrival_airport_id`, `airline_id`, `airline_name`, `flight_number`, `departure_on`, `departure_time`, `arrival_on`, `arrival_time`, `status`, `aircraft_type`, `aircraft_registration`, `seat`, `cabin_class`, `notes`. |
| `trips` | `name`, `description`, `started_on`, `started_on_precision`, `ended_on`, `ended_on_precision`. |
| `residences` | `country_code`, `city_id`, `started_on`, `ended_on`, `started_on_precision`, `ended_on_precision`, `note`. |
| `wishlist_entries` | `country_code`, `city_id`, `note`. |

Visits preserve day, month or year precision; residences preserve day or month precision. Trip dates and their precision may be null. Flight departure date and both airport references are required; optional aviation metadata and arrival information retain their stored values. The export schema represents flight status and nullable cabin class as strings, rather than enforcing the declared aviation literal aliases at this boundary.

### Relationships and portable identity

Personal records retain stable `portable_id` values across export and import. The repository builds a separate internal-to-portable identity map for each record type. It rejects duplicate internal or portable identities within each map.

Relationships are checked against the user's exported internal identities before translation. The optional city-to-country visit link and both endpoints of every trip association are then rewritten using portable IDs. A missing or foreign endpoint causes export generation to fail rather than silently dropping the relationship.

`data.trip_associations` contains three collections:

| Collection | Fields |
| --- | --- |
| `country_visits` | `trip_id`, `country_visit_id` |
| `city_visits` | `trip_id`, `city_visit_id` |
| `flights` | `trip_id`, `flight_id` |

Associations are explicit. Trips do not own the associated records, and the export does not reconstruct relationships from dates or geographical proximity. Personal collections are sorted by portable UUID and trip associations by their translated endpoint IDs.

Portable identities are not credentials or proof of ownership. Import must establish ownership independently for the authenticated destination account.

### Preferences

`data.preferences` contains the effective `appearance`, `language`, `distance_unit` and `country_counting_system`, including defaults when no preference row exists. Reading defaults does not create a preference row.

`data.continent_overrides` contains explicitly stored `country_code` and `continent` pairs. It does not contain a full list of effective continent assignments. See [Preferences](preferences.md).

### Reference data

The repository resolves a minimal catalog subset from the personal records and continent overrides.

| Collection under `reference_data` | Fields |
| --- | --- |
| `countries` | `code`, `name`, `alpha3_code`, `continent` |
| `cities` | `id`, `country_code`, `name`, `ascii_name`, `latitude`, `longitude`, `population`, `feature_code` |
| `airports` | `id`, `ident`, `iata_code`, `icao_code`, `name`, `municipality`, `country_code`, `latitude`, `longitude`, `timezone_id`, `type`, `scheduled_service`, `source_country_code` |
| `airlines` | `id`, `name`, `iata_code`, `icao_code`, `callsign`, `country_name`, `source_key` |

Direct country references come from country visits, residences, wishlist entries and continent overrides. City references come from city visits, residences and wishlist entries. Airport references come from both endpoints of flights; airline references come from non-null flight airline IDs.

Countries referenced by the selected cities and airports are included as indirect dependencies. Nullable airport country codes do not introduce dependencies. Catalog records are sorted by country code or numeric ID. Every requested reference must resolve; missing catalog entries fail the export.

Catalog identifiers describe references in the source document. They are distinct from portable personal record identities and must not be assumed to identify the same catalog entity in another installation without resolution.

## Backend implementation

`app/api/account.py` obtains the authenticated user ID and the database engine from the request session. `PersonalExportService` opens a separate read transaction using `sqlite_read_session()` in `app/db/read_transactions.py`.

The helper requires SQLite, opens a dedicated connection and issues an explicit `BEGIN`. This establishes consistent reads across subsequent queries even under legacy SQLite driver transaction control. The bound SQLAlchemy session disables autoflush and expiration on commit. The helper does not reserve the writer lock and rolls back the connection when leaving the context, including on failure.

Within that transaction the service reads effective preferences, all personal records, trip associations, continent overrides and required reference data. It constructs the document before leaving the transaction. The export does not commit changes or create persistent export records.

`PersonalExportRepository` scopes all six personal record queries by user ID. Association queries join against trips owned by that user, then validate the referenced records against the ownership-scoped collections. Serialization uses explicit export schemas rather than dumping ORM entities or database tables.

Authentication belongs to the calling API boundary; the service accepts a user ID and does not authenticate independently.

## Frontend implementation

The feature resides under `lib/features/account/`. The authenticated gateway provides `PersonalExportRepository`; `openPersonalExport()` creates a route-scoped Cubit and selects a platform-specific `PersonalExportDelivery` implementation. The export page is also accessible from the account deletion workflow.

### Retrieval

`ApiPersonalExportRepository` requests `account/export` with `Accept: application/json` and Dio's byte response type. It requires HTTP 200, non-empty bytes and an `application/json` media type, ignoring media-type parameters and case.

The client preserves the original server bytes in an immutable `PersonalExportFile`. It does not parse or re-encode the JSON or independently validate its schema. Only filenames matching `beenaround-export-YYYY-MM-DD.json` are accepted from `Content-Disposition`; otherwise the client generates a filename using its current UTC date.

HTTP 401 maps to unauthorized, HTTP 503 and failures without a response map to unavailable, and other HTTP failures map to unexpected. Invalid successful responses and delivery failures have separate failure categories.

### Operation lifecycle

`PersonalExportCubit` coordinates downloading and delivering the document. Its state describes the operation rather than storing document bytes. The export action is disabled during an operation; recoverable failures can be retried. Dismissed delivery returns to idle, while successful delivery produces completion feedback.

The Cubit captures the original authenticated user ID and session generation. It checks these values and an operation generation before accepting download results, initiating delivery and accepting delivery results. The delivery adapter receives a callback to recheck the session before handing off the file.

Authentication changes, closure of the authentication stream and unauthorized export responses invalidate the operation. Disposal invalidates pending results and cancels the subscription. The navigation helper independently monitors the owning session and removes the exact export route when invalidated. These guards prevent late results from being delivered to a different authenticated session; they do not cancel every underlying network or operating system operation.

### Platform delivery

| Platform | Delivery |
| --- | --- |
| Native | Writes the original bytes to a uniquely created temporary directory and opens the system share sheet through `share_plus`. |
| Web | Creates an `application/json` Blob, an object URL and a temporary hidden download anchor. |

Native delivery checks session validity around temporary directory creation, file writing and share initiation. The share sheet receives a layout-derived anchor rectangle. A dismissed share returns dismissed; success and unavailable share-result status are treated as completed. The temporary directory is deleted recursively in `finally`, on a best-effort basis.

Web delivery checks session validity before creating the download and immediately before clicking the anchor. It removes the anchor in `finally`. The object URL is revoked immediately if download initiation did not occur, or after 30 seconds if it did.

Completion indicates delivery initiation or the platform's reported sharing outcome, not proof of permanent storage. An export already handed to the browser or operating system cannot be recalled by invalidating the session.

## Testing

Backend coverage is located in `tests/test_account_api.py`, `tests/test_read_transactions.py` and `tests/test_portable_identity_migration.py`. These files cover the account API, read transaction behavior and portable identity migration respectively.

Frontend coverage is located in:

- `test/features/account/data/api_personal_export_repository_test.dart`: byte preservation, filename handling, immutable bytes, content-type validation and failure mapping.
- `test/features/account/application/personal_export_cubit_test.dart`: delivery, concurrent operation prevention, retry, dismissal, session invalidation and disposal.

Manual export functionality has been confirmed. Complete page/navigation coverage and final cross-platform regression verification remain outstanding.

## Limitations

The complete document is generated and delivered in memory. Large histories may require streaming or resource limits in a future version. Native cleanup is best effort; abrupt termination or filesystem errors may leave temporary files. Recipient applications may also have platform-specific file retention requirements.

There is no encrypted, selective, date-filtered or scheduled export, persistent export history, background export job or administrative export of another user's data. CSV and third-party formats are outside the native export contract.

Native JSON import is a separate workflow with its own validation and persistence rules. A personal export does not replace a full instance backup.

## Related documentation

- [Profile](profile.md)
- [Account Management](account-management.md)
- [Preferences](preferences.md)
- [Administration](administration.md)
