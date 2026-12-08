# Global wishlist

The global wishlist records countries and cities a user wants to visit, with an optional personal note for each destination. It is independent of visits, residences, flights and Trips. A destination can be Been, Lived and Wish at the same time.

Wishlist membership is private to the account. Entries do not have travel dates, priorities, budgets or Trip associations. Trip-specific planned destinations are outside the scope of this feature.

## Domain rules

- Each entry belongs to one user and references exactly one existing catalog country or city.
- A user can wishlist each country or city once. Different users can wishlist the same destination independently.
- Country and city membership are independent. Adding Lisbon does not implicitly add Portugal, and adding Portugal does not add its cities.
- A city creation request can explicitly include its country. Both additions are handled in one transaction.
- Repeated creation returns existing entries without changing their notes or creating duplicates.
- Notes belong to individual entries. Editing a note cannot change the destination.
- Removing an entry leaves other wishlist entries and travel records untouched.
- Wishlist membership does not establish a visit or residence and does not increase explored-place totals.

## Persistence

`WishlistEntry`, defined in `backend/app/models/wishlist_entry.py`, maps to `wishlist_entries` and uses `PortableIdentityMixin` and `TimestampMixin`.

| Field | Meaning |
|---|---|
| `id` | Internal UUID primary key |
| `portable_id` | Stable UUID used by personal data export and import |
| `user_id` | Owning user UUID |
| `country_code` | Nullable ISO alpha-2 catalog reference |
| `city_id` | Nullable GeoNames catalog reference |
| `note` | Nullable plain-text note |
| `created_at` | Creation timestamp |
| `updated_at` | Modification timestamp |

The database enforces the following constraints:

| Constraint | Behavior |
|---|---|
| `uq_wishlist_entries_user_portable_id` | Portable identity is unique within an account |
| `ck_wishlist_entries_exactly_one_destination` | Exactly one destination reference must be non-null |
| `ix_wishlist_entries_user_country_unique` | Unique country membership per user |
| `ix_wishlist_entries_user_city_unique` | Unique city membership per user |
| User foreign key | `ON DELETE CASCADE` |
| Country and city foreign keys | `ON DELETE RESTRICT` |

The nullable destination columns allow country and city entries to coexist in the same table. A city's country is resolved through the catalog, not duplicated in the wishlist row. Notes use a `Text` column; the 1,000-character limit is enforced by request validation rather than a database length constraint.

Alembic revision `e127e3a53525` introduced the global wishlist. Subsequent migrations extended the model; the introducing revision is not the current migration head.

## Backend implementation

| Component | Responsibility |
|---|---|
| `app/api/wishlist_entries.py` | Authenticated REST endpoints and HTTP error mapping |
| `app/schemas/wishlist_entries.py` | Creation, note update and response contracts |
| `app/services/wishlist_entries.py` | Atomic creation, note updates and deletion |
| `app/repositories/wishlist_entries.py` | Owner-scoped queries, catalog lookups and persistence |
| `app/models/wishlist_entry.py` | Database mapping and constraints |

`WishlistEntryRepository.list_for_user()` returns entries ordered by creation timestamp descending, then ID descending. `get_for_user()`, `get_country_entry()` and `get_city_entry()` restrict queries to the supplied owner. Catalog lookups use shared country and city primary keys.

The repository supports caller-owned transactions through `commit=False`. Creation and note updates flush changes in this mode; deletion executes an owner-scoped DELETE and reports whether one row was removed.

### Atomic writes

All three mutation services (`add_wishlist_entries()`, `update_wishlist_entry()` and `delete_wishlist_entry()`) use `sqlite_write_session()`. The API resolves the configured engine from its database session. The dedicated write transaction starts with `BEGIN IMMEDIATE`, before membership or ownership checks, and commits on success or rolls back on failure.

Creation validates the selected catalog destination and checks existing membership before inserting. For a combined request, it resolves the city first and then its catalog country. A failure during the second addition rolls back the first. Newly created entries are refreshed before leaving the transaction so their timestamps are available for serialization.

The transaction coordinates concurrent writers; unique indexes remain the final integrity guarantee. Lock timeouts and other database failures are still possible.

Note updates first retrieve an owned entry, change its note and refresh the persisted representation. Deletion matches both entry ID and user ID. Missing or inaccessible entries raise `WishlistEntryNotFound`; unknown catalog destinations raise `WishlistDestinationNotFound`.

See [Database architecture](../architecture/database.md) and [ADR-0005](../decisions/0005-sqlite-persistence.md).

## REST API

All endpoints require an authenticated user.

| Method | Path | Successful response |
|---|---|---|
| GET | `/api/v1/wishlist` | 200, `items` and `total` |
| GET | `/api/v1/wishlist/{entry_id}` | 200, owned entry |
| POST | `/api/v1/wishlist` | 201 if any entry is created; otherwise 200 |
| PATCH | `/api/v1/wishlist/{entry_id}` | 200, updated entry |
| DELETE | `/api/v1/wishlist/{entry_id}` | 204, no body |

### Creation

`WishlistEntryCreate` forbids unknown fields and accepts exactly one non-null destination. Country codes are trimmed, uppercased and validated as two ASCII letters. City IDs must be strictly positive integers; numeric strings and booleans are not accepted as city IDs.

Add a country:

```json
{"country_code": "PT", "note": "Visit the Azores."}
```

Add a city and explicitly include its country:

```json
{"city_id": 2267057, "include_country": true, "note": "Explore Alfama."}
```

`include_country` defaults to false and can only be true for a city request. It is not persisted. The optional note defaults to null, has a maximum length of 1,000 characters, and is trimmed; blank notes become null.

For combined creation, the note applies only to the city. A newly created country entry has no note. Any existing city or country entry retains its original note, even if the request supplies a different one.

`WishlistEntryCreateResponse` contains two arrays, `created` and `existing`. Each contains full entry representations. A mixed result returns 201; a request in which all destinations already exist returns 200. Neither case is an error.

### Note updates

`WishlistEntryUpdate` requires the `note` key and forbids all other fields. For example:

```json
{"note": "Explore Alfama and Belém."}
```

Clear the note explicitly:

```json
{"note": null}
```

An empty object is invalid. Blank strings normalize to null, and the same maximum length applies as for creation. Destination changes require separate explicit removal and addition operations.

### Responses and errors

`WishlistEntryResponse` contains `id`, `country_code`, `city_id`, `note`, `created_at` and `updated_at`. It does not expose `user_id` or `portable_id`. Display names are resolved through the geographic catalogs.

| Status | Meaning |
|---|---|
| 401 | Missing or invalid authentication |
| 403 | Request rejected by applicable CSRF protection |
| 404 | Unknown catalog destination or missing/inaccessible entry |
| 422 | Invalid request body or path UUID |

See [API design](../architecture/api-design.md) for shared conventions.

## Flutter implementation

The feature lives under `frontend/lib/features/wishlist/`, with domain, data, application and presentation boundaries.

`WishlistEntry` parses the API representation and rejects JSON containing both destination references or neither. `WishlistEntryInput` provides separate country and city constructors, validates identifiers and normalizes notes. `WishlistCreationResult` preserves the distinction between newly created and existing entries.

`WishlistRepository` defines list, detail, creation, note update and deletion operations. `ApiWishlistRepository` implements them through the authenticated `ApiClient`, maps Dio failures using `ApiErrorMapper`, and trims and URI-encodes non-empty entry IDs. List and parsed creation result collections are immutable. Note updates always send the `note` key, including when clearing it.

### State management

| Cubit | Responsibility |
|---|---|
| `WishlistCubit` | Load and refresh the current user's entries |
| `AddWishlistEntryCubit` | Submit an explicit destination addition |
| `WishlistEntryActionsCubit` | Edit a note or remove an entry |

`WishlistCubit` distinguishes initial, loading, ready and failure states. It retains previously loaded entries during refresh and failure, and uses request generations to ignore outdated responses and responses received after closure. `WishlistState` exposes distinct country codes and city IDs, counts and exact destination lookups. A retained list is not proof that the latest refresh succeeded.

Both mutation Cubits prevent concurrent submissions and repeated submissions after success until explicitly reset. They retain API error messages or provide a generic fallback for unexpected failures. Failed operations can be retried. Creation state distinguishes fully existing, newly created and mixed results; action state records the updated entry or deleted entry ID.

## User workflows

### Add a destination

The standard Add Destination flow offers the Wish registration type, an optional note and, for cities, an explicit option to add the containing country. The form submits a `WishlistEntryInput` through `AddWishlistEntryCubit`. A successful response may represent an existing entry rather than a new insertion. An API failure keeps the form available for correction or retry.

### Edit or remove an entry

Country Details and catalog-based City Details expose `WishlistEntryControls` when the exact destination is wishlisted. The heart chip opens removal confirmation; the edit button opens the note dialog.

`showEditWishlistNote()` initializes the field with the existing note, enforces a 1,000-character input limit and enables saving only when the trimmed text differs. Empty text is submitted as null. The dialog disables editing and action buttons while saving and displays errors without closing on failure.

`showRemoveWishlistEntry()` asks for confirmation before deleting the selected entry. It uses a Cupertino alert on native iOS and a Material alert elsewhere. Its default message explains that visits and residences are unaffected. A failed deletion leaves the dialog open with an error.

Both dialogs return a success flag. The details pages refresh `WishlistCubit` after successful operations, subject to mounted and Cubit lifecycle checks. They do not mutate visit or residence state.

### After recording travel

The standard registration flow can offer to remove a destination from the wishlist after successfully recording a visit or residence. It refreshes wishlist data first and checks for an exact country or city match only when the source is ready.

The user can keep the entry or explicitly confirm removal. The new travel record already exists independently of this optional operation; declining removal or encountering a deletion failure does not undo it. Removing a city does not remove its country, or vice versa.

The contextual Trip Picker creation flow does not run wishlist follow-ups. See [Explore](explore.md) for the wider registration workflow and Trip suggestions.

## Explore, Map and Statistics

Explore Countries combines explicit country visits, residences and wishlist entries. A country can appear solely because it is wishlisted, but a city wishlist entry does not imply country membership. Explore Cities resolves catalog metadata for cities referenced by any of the three sources and displays each destination once, even when several statuses apply.

Explore retains complete destination snapshots during refresh and provides recovery paths for source failures. Wishlist-only cities can open catalog-based City Details without fabricated visits. The legacy visit-based City Details entry point does not independently observe wishlist state.

Map uses wishlist membership as a separate destination status. Map selection and filtering do not create or delete entries. Wishlist destinations do not contribute to explored-country or explored-city totals, flight counts or distance. Geography personal-detail statistics aggregate explicit wishlist countries and cities separately for the authenticated user.

See [Countries](countries.md), [Cities](cities.md), [Map](map.md) and [Statistics](statistics.md).

## Personal data and privacy

Wishlist entries participate in personal data export and import through portable identities. Import also checks natural destination identity to avoid duplicate membership. These operations remain separate from ordinary REST creation; see [Personal data export](personal-data-export.md) and [Personal data import](personal-data-import.md) for the portable format and conflict rules.

The API derives ownership from `CurrentApiUser`, never from a client-supplied user ID. Collection queries, individual retrieval, updates and deletion are owner-scoped. Missing and foreign-owned entries receive the same not-found response. Cookie-authenticated mutations remain subject to CSRF protection.

Deleting an account removes its wishlist entries through the user foreign key without deleting shared catalog data. Notes are personal data and should receive the same protection as the rest of the user's travel history.

See [Authentication](../architecture/authentication.md), [Security](../architecture/security.md) and [Privacy](privacy.md).

## Testing

Backend coverage is organized into `test_wishlist_entry_model.py` and the `test_wishlist_entries_{repository,schemas,service,api,concurrency}.py` modules. Existing test cases address destination constraints, owner isolation, strict IDs, note normalization and length limits, idempotent creation, combined creation rollback, concurrent writers, note preservation on repeated POST, note clearing and deletion independence.

Flutter tests under `test/features/wishlist/` cover input and response parsing, repository contracts, state transitions, stale responses, duplicate submission guards, retries and note/removal dialogs. Explore widget tests cover Wish-only destinations, independent country and city membership, multiple statuses, refresh failures and optional removal after successful visit or residence registration.

See [Testing](../development/testing.md) for execution instructions.

## Current limits

The global wishlist is a collection of desired destinations with optional notes, not a planning calendar. It does not support custom ordering, priorities, sharing or Trip-specific planned destinations. Adding these capabilities would require explicit domain and UX decisions without changing the meaning of existing wishlist membership.
