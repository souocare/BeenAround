# Personal Data Import

## Overview

Personal Data Import restores travel history from a native BeenAround JSON export into the authenticated user's account. It supports transfers between accounts and instances without requiring a database backup or access to the source server.

Import is a non-destructive merge, not a replacement of the destination account. Existing travel records are never overwritten or deleted. The user analyzes a document before confirming its import. Blocking issues prevent the entire operation; warnings describe conditions that can be preserved safely under the import policy.

The supported document format is `beenaround.personal-export`, schema version `1`. See [Personal Data Export](personal-data-export.md) for the document structure and portable identities.

## Scope

The import supports country visits, city visits, flights, trips, residences, wishlist entries, city-to-country visit links and trip associations. Preferences and continent overrides can be included explicitly; they are excluded by default.

Account credentials, identity, sessions, administrative privileges and instance settings are outside the import contract. Shared catalog entries are resolved against the destination instance rather than created or updated from the document.

## Document validation

The document is untrusted input. Parsing and logical validation take place before opening a database transaction.

`parse_personal_import` requires a non-empty UTF-8 JSON object with the expected format and an integer schema version of exactly `1`. Duplicate JSON properties, non-standard numeric constants, malformed JSON and schema violations are rejected. Strict Pydantic JSON validation uses the export schemas, which forbid additional fields and non-finite numeric values.

| Resource | Maximum |
| --- | ---: |
| Request body | 20 MiB (20,971,520 bytes) |
| Personal records, including continent overrides | 50,000 |
| Trip associations across all three collections | 100,000 |
| Reference records across all four catalogs | 100,000 |
| Residences | 500 |

The residence limit is additional to the overall personal record limit. These limits apply to the supplied document, not the total history already stored in the destination account.

`validate_personal_import` performs database-independent logical validation:

- Reuses the existing creation schemas for all six personal record types, excluding portable IDs and historical timestamps from creation-schema validation. A record is rejected if validation would normalize its business content rather than preserve it.
- Requires unique portable IDs within each record collection, unique wishlist destinations, unique trip association pairs and unique continent override country codes.
- Requires unique reference identities, including airport identifiers and non-null airline source keys. Country codes must be two uppercase ASCII letters; numeric catalog IDs must be positive. Coordinates, population and non-blank identifiers are checked where applicable.
- Requires all referenced personal records and catalog entries to exist within the source document, including the countries referenced by catalog cities and airports.
- Reuses the city-to-country visit association and residence destination domain rules, including visit date compatibility and country consistency.
- Validates continent overrides against the current assignment policy, even when preference import is disabled.

Residence overlap decisions involving existing destination records are deferred to planning. A structurally valid document is not necessarily importable into a particular instance.

## Catalog resolution

The resolver collects the references required by personal records, including indirect country dependencies from referenced cities and airports. Countries used only by continent overrides are required for destination resolution only when preferences are included. Unused source catalog entries are validated as part of the document but do not require a destination match.

| Catalog | Resolution rule |
| --- | --- |
| Countries | Match country code and verify alpha-3 code. |
| Cities | Match GeoNames ID and verify country code. |
| Airports | Match OurAirports ID and verify `ident`. |
| Airlines | Match source key when available; otherwise require an unambiguous normalized-name and aviation-code match. |

Airline database IDs are not assumed to be portable. When a source key is present, the resolver requires that key and rejects contradictory IATA or ICAO codes when both sides provide them. It does not fall back to name matching if the key is missing locally or incompatible.

Without a source key, at least one source aviation code must exist. Candidates must have the same name after whitespace collapsing and case folding, at least one matching aviation code, and no contradictory available codes. Exactly one candidate must satisfy these rules.

Catalog queries use batches of up to 500 distinct lookup values. Resolution returns mappings from source to destination identities or blocking issues with a catalog kind, source ID and issue code:

| Code | Meaning |
| --- | --- |
| `not_found` | No suitable destination entry exists. |
| `identity_mismatch` | A matched identifier has incompatible identity information. |
| `ambiguous` | More than one airline satisfies the fallback matching rules. |
| `insufficient_identity` | An airline has neither a source key nor an aviation code. |

If any required reference is unresolved, no merge plan or confirmation token is produced. The destination catalogs remain unchanged.

After successful resolution, `remap_personal_import` produces a copy of the personal data using destination catalog IDs. Portable personal IDs and personal relationships are preserved. Continent overrides are omitted from this remapped dataset when preference import is disabled.

## Merge planning

Planning compares the remapped source against the destination user's existing history expressed in portable identities. It does not access the database directly or mutate either dataset.

### Personal records

For each record type, the planner classifies source records as new, unchanged or conflicting:

| Condition | Decision |
| --- | --- |
| Portable ID absent from the destination collection | New, subject to additional wishlist and residence rules. |
| Same portable ID and equivalent business content | Unchanged. |
| Same portable ID but different business content | Blocking `record_content_mismatch`. |

Equivalence compares all business fields after catalog remapping, excluding `id`, `created_at` and `updated_at`. Differences in timestamps alone do not trigger a conflict. Equivalent existing records retain their current metadata.

Portable identity is scoped by record type and destination user. Distinct portable IDs are not generally deduplicated by matching dates, names or other travel content.

### Wishlist

Wishlist entries additionally use the destination pair `(country_code, city_id)` as a natural identity. A new portable ID referring to an existing equivalent destination is classified as unchanged. If the destination matches but business content differs, the planner reports `wishlist_destination_mismatch`. Existing notes are not silently replaced.

### Residences

Residence periods are compared through the shared precision-aware overlap classifier.

Equivalent existing residences included in the source are treated as part of the restored history rather than independent local records. A new residence overlapping an independent existing residence is blocked with `residence_overlap`.

Overlaps within the source history may be preserved. The planner reports at most one `source_residence_overlap` warning per accepted new residence that overlaps another source residence. Warnings do not prevent confirmation. This preserves historical overlaps without granting blanket permission to introduce overlaps with unrelated local history.

### Trip associations

Associations are compared using pairs of portable IDs. Missing trip-country visit, trip-city visit and trip-flight associations are added; existing pairs are unchanged. Destination associations absent from the source are retained. Trips remain independent of the records they organize.

### Preferences

When `include_preferences=false`, no preference changes are planned. When enabled, differing effective general preferences are replaced with the source values. Source continent overrides that differ from existing explicit overrides are upserted; destination overrides absent from the source are retained.

The repository applies these override changes directly. This is a merge of explicit override values, not a full replacement or reset of the destination's geographic preferences.

## Preview and confirmation

`PersonalImportService.preview` parses and validates the document, then resolves references, reads existing personal data and builds a plan within a dedicated SQLite read transaction. The explicit `BEGIN` provides a consistent snapshot; the read transaction is rolled back on exit and does not reserve the writer lock.

A successful, conflict-free preview includes a deterministic SHA-256 fingerprint. The fingerprint binds:

- Import strategy version (`1`).
- Destination user UUID.
- SHA-256 digest of the original document bytes.
- The preference import option.
- Existing portable personal data, including timestamps and associations; preferences and overrides are excluded when preference import is disabled.
- Resolved catalog identity mappings.

The payload is serialized as sorted-key compact JSON with ASCII escaping and non-finite numbers disabled, then hashed. The resulting token is 64 lowercase hexadecimal characters. It is not a secret, authentication credential, signed authorization grant or stored server-side plan. There is no explicit time-based expiration in this fingerprint implementation.

Confirmation must submit the same original document bytes, option and token. Even a whitespace-only edit to the source document changes its digest. Changes to existing personal history can invalidate the preview even when unrelated to the imported records. Changes to catalog resolution mappings can also invalidate it; the fingerprint does not hash every catalog field.

A preview may be valid with no changes. The API produces a token in that case, but the Flutter workflow presents the history as up to date instead of offering confirmation.

## Transactional persistence

`PersonalImportService.execute` parses and validates the source again, then opens a dedicated SQLite write transaction using `BEGIN IMMEDIATE`. This reserves the writer lock before destination reads and planning.

The service rebuilds the preview from the current transaction snapshot. If it contains blocking issues, execution fails with `import_blocked`. Otherwise, the service compares the newly calculated fingerprint against the supplied token using `compare_digest`. A mismatch fails with `stale_preview`.

Only the newly rebuilt, approved plan is passed to `PersonalImportRepository.persist_plan`. The repository does not commit independently.

Persistence proceeds in dependency order:

1. Load portable-to-internal identity maps for the destination user's country visits, city visits, flights and trips.
2. Insert new country visits and flush before inserting linked city visits.
3. Insert new city visits, flights, trips, residences and wishlist entries, then flush all personal records.
4. Insert missing trip associations using the destination internal IDs.
5. Apply requested preference changes and upsert planned continent overrides.
6. Flush and commit the transaction through `sqlite_write_session`.

Each new personal record receives a fresh internal UUID and the destination user's ID. The source portable ID and original creation and update timestamps are retained. Relationships are translated using ownership-scoped identity maps; missing relationships raise an integrity error rather than being silently dropped.

An approved plan with no changes returns without inserting or updating records. Exceptions during persistence or commit cause rollback. The service returns the plan only after successful commit.

Reimporting the same document after a fresh analysis should classify equivalent restored records and associations as unchanged. This is merge idempotence, not a guarantee that a previously issued token can be replayed after a successful import. Independent records with different portable identities may still be added, subject to the special wishlist and residence rules.

## REST API

Both endpoints require the current authenticated API user and use the configured database engine. They accept the native JSON document as the raw request body, not multipart form data.

| Method | Path | Purpose |
| --- | --- | --- |
| POST | `/api/v1/account/import/preview` | Analyze without modifying personal data. |
| POST | `/api/v1/account/import` | Execute a confirmed merge atomically. |

Both accept the boolean query parameter `include_preferences`, defaulting to `false`. Confirmation additionally requires `X-Import-Preview-Token`.

The request media type must be `application/json`; media-type parameters are permitted. Only identity content encoding is accepted. A supplied Content-Length must be a non-negative integer within the size limit. The actual streamed body is independently bounded, including when Content-Length is absent. Synchronous parsing, planning and database work run in a thread pool rather than on the asynchronous event loop.

Successful responses use HTTP 200 and `Cache-Control: no-store`. Explicitly handled import errors also use `no-store`.

### Preview response

| Field | Meaning |
| --- | --- |
| `can_import` | All required references resolve and the plan has no conflicts. |
| `has_changes` | The plan contains new records, associations or preference changes. |
| `include_preferences` | The option used for analysis. |
| `summary` | Plan summary, or null if catalog resolution failed. |
| `catalog_issues` | Unresolved reference details. |
| `conflicts` | Blocking personal record conflicts. |
| `warnings` | Non-blocking source residence overlap warnings. |
| `preview_token` | Fingerprint for an importable plan, otherwise null. |

A blocked plan can still have changes and a summary. Catalog resolution failure instead produces no plan, no summary, no token, no personal conflicts or warnings, and both flags are false.

The summary contains `new`, `unchanged` and `conflicts` counts for each of `country_visits`, `city_visits`, `flights`, `trips`, `residences` and `wishlist_entries`. Aggregate fields are `new_records`, `unchanged_records`, `conflicting_records`, `new_associations`, `unchanged_associations`, `preferences_changed` and `continent_overrides_changed`.

Catalog issues contain `kind`, `source_id` (string or integer) and `code`. Conflicts contain record `kind`, portable `source_id`, `code` and nullable portable `existing_id`. Warnings contain record `kind`, portable `source_id`, `code` and nullable portable `related_id`.

Confirmation returns an object containing `summary` for the committed plan. It does not return the imported records themselves.

### Errors

| Status | Condition |
| --- | --- |
| 400 | Invalid or missing confirmation token; invalid Content-Length. |
| 401 | Authentication required. |
| 403 | Request forbidden, including applicable web CSRF checks. |
| 409 | Confirmation blocked (`import_blocked`) or preview outdated (`stale_preview`). |
| 413 | Request exceeds the body size limit. |
| 415 | Unsupported media type or content encoding. |
| 422 | Invalid native document or logical validation failure. |
| 500 | Handled import/export integrity or database integrity failure. |
| 503 | Database operational failure. |

The two confirmation conflict responses expose a `detail` object with a stable `code` and human-readable `message`. Invalid documents return sanitized validation messages rather than raw Pydantic errors containing source data. Database integrity and operational errors use generic messages.

## Backend architecture

| Component | Responsibility |
| --- | --- |
| `app/api/personal_import.py` | Authentication boundary, bounded body reading, endpoint orchestration and error mapping. |
| `app/api/personal_import_responses.py` | Convert internal plans into public response contracts. |
| `app/schemas/personal_import.py` | Parsing and resource limits. |
| `app/schemas/personal_import_result.py` | Public preview and execution schemas. |
| `app/services/personal_import_validation.py` | Database-independent logical validation. |
| `app/services/personal_import_references.py` | Destination catalog resolution. |
| `app/services/personal_import_remapping.py` | Translate catalog references without changing portable identities. |
| `app/services/personal_import_plan.py` | Internal plan, conflict and warning contracts. |
| `app/services/personal_import_planning.py` | Pure merge decisions. |
| `app/services/personal_import_fingerprint.py` | Deterministic preview fingerprint. |
| `app/services/personal_import.py` | Coordinate preview and transactional execution. |
| `app/repositories/personal_import.py` | Catalog queries and plan persistence. |
| `app/db/read_transactions.py`, `app/db/write_transactions.py` | SQLite transaction boundaries. |

Existing personal history is read through `PersonalExportRepository`, with effective preferences obtained through `UserPreferencesService`. This keeps export and import comparison aligned on the same portable representation.

## Flutter workflow

The feature belongs to the account feature under `lib/features/account/` and is opened through Profile > Import My Data.

The user selects a JSON file, optionally enables preference import, analyzes the file, reviews the preview and explicitly confirms an importable plan with changes. The preview presents per-collection counts, preference changes, catalog issues, conflicts and warnings. An up-to-date preview offers Done; a blocked preview shows Import Unavailable. The user can analyze again before confirmation. During execution, the page disables ordinary back navigation using `PopScope` and hides the implied app-bar back button. Completion displays the result summary.

### File selection and transport

`DevicePersonalImportFilePicker` uses `file_picker` with a JSON extension filter and accepts exactly one selected file. Cancellation returns null. It checks available file length metadata and enforces the 20 MiB limit while reading the byte stream. Empty files and incorrect extensions are rejected.

`PersonalImportFile` holds an immutable copy of the original bytes and the filename. The repository decodes UTF-8 and checks that re-encoding produces exactly the original bytes before constructing a replayable request body. It does not parse and reserialize the JSON document.

`ApiPersonalImportRepository` uses the shared API client, sends the option as a query parameter, and adds the confirmation token header only for execution. Send and receive timeouts are each two minutes. Both responses must have status 200, a non-null body and JSON media type.

`PersonalImportResponseMapper` checks required fields, known issue codes, non-negative integer counts, aggregate count consistency, token format and consistency between flags, issues, summary and token. It rejects unexpected preference changes when the option is disabled and rejects a successful execution summary containing conflicts. The repository and Cubit also check that the preview echoes the requested preference option.

### Application state

`PersonalImportCubit` coordinates the workflow with the phases `idle`, `selecting`, `ready`, `analyzing`, `preview`, `importing`, `completed`, `failure` and `invalidated`.

The selected bytes remain private to the Cubit rather than being exposed in presentation state. State contains file metadata, the selected option, preview, result and failure information. Busy operations prevent overlapping selection, analysis and confirmation. Canceling the file picker restores the previous state. Selecting another file, clearing the file or changing the option invalidates the previous preview.

Confirmation requires an importable preview with changes, a summary, a token, no blocking issues, a selected file and matching options. A failed confirmation requires a new analysis before another confirmation. The original file is retained for reanalysis unless the session is invalidated or the file is cleared. Successful completion clears the file.

HTTP failures are mapped into domain failures: unauthorized, forbidden, stale preview, blocked import, file too large, unsupported media type, invalid document, unavailable and unexpected. Invalid response contracts and file reading failures are handled separately.

### Session ownership and refresh

The Cubit captures the authenticated user ID and session generation when created. It checks session validity and operation generation after asynchronous work, discards late results, and permanently invalidates the workflow on session loss or unauthorized responses. Invalidation and closure release the selected file reference.

`openPersonalImport` creates a route-scoped Cubit and removes the exact route when its owning session becomes invalid. It returns true when confirmation was attempted and the original session remains valid, not only when a success response was received.

This distinction matters because a network failure or invalid response can occur after the server commits. On return to Profile, the caller checks that the original session and user remain current before refreshing Explore, Preferences and Profile statistics. A fresh analysis is the appropriate way to establish the current import state after an uncertain result.

## Security and privacy

The API derives destination ownership from authentication, never from the imported document. Web requests remain subject to the application's CSRF protection. Personal identity maps and existing history queries are scoped to the destination user. Shared catalogs are read-only during import.

The fingerprint prevents confirmation against a different document or destination snapshot under the current merge strategy; it does not replace authentication or authorization. Authentication is performed at the API boundary. The import service receives a user ID, not an authenticated session, and does not explicitly revalidate session revocation or account status inside the write transaction.

Client-side session guards prevent stale results from being presented in another session, but cannot undo a request already committed on the server. Export files contain private travel history and should be handled as sensitive data.

## Testing

Backend coverage is located primarily in `tests/test_account_api.py` and `tests/test_personal_import_parser.py`, with supporting portable identity and read transaction tests in `tests/test_portable_identity_migration.py` and `tests/test_read_transactions.py`.

The account API tests cover native document acceptance and rejection, catalog matching and incompatible identities, different airline IDs, new and equivalent history, portable identity conflicts, wishlist natural identity, restoration across accounts, stale previews, rollback, independent residence overlaps, authentication and CSRF.

Flutter tests in `test/features/account/application/personal_import_cubit_test.dart` cover selection, analysis and confirmation of the original document, option changes, reanalysis after failed confirmation and late confirmation after session invalidation. `test/features/account/data/api_personal_import_repository_test.dart` covers repository behavior, inconsistent preview responses and conflict mapping.

## Current limitations

Only native schema version 1 is supported. There is no third-party format conversion, automatic conflict resolution, selective record import, destructive replacement or catalog repair workflow. A blocking issue prevents the entire merge. General preference replacement is optional but is not configurable per field.

The workflow buffers bounded documents in memory and uses synchronous SQLite transactions. Large histories can increase planning cost and write-lock duration. Source documents exceeding import limits cannot be restored through this endpoint as a single operation. The preview fingerprint is deliberately conservative about changes to existing history; users may need to analyze again after unrelated edits.

## Related documentation

- [Personal Data Export](personal-data-export.md)
- [Preferences](preferences.md)
- [Account Management](account-management.md)
- [Profile](profile.md)
