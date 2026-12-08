# Residences

BeenAround keeps residence history separate from visits, flights, Trips, and the wishlist. A `Residence` records a completed period during which a user lived in a country or city. Explore, Map, and selected Statistics metrics use these records to show where the user has lived (`Lived`).

A residence does not create a `CountryVisit` or `CityVisit`. Users can have `Been`, `Lived`, and `Wish` status for the same destination without one status replacing another.

This document covers the residence model, its API, overlap confirmation, and integration with the rest of the application. See [Explore](explore.md) for the combined destination view and [Domain Model](../architecture/domain-model.md) for cross-feature rules.

## Residence records

A residence belongs to one user and refers to a catalog country, with an optional city in that country. Users can record several residence periods, including repeated stays in the same location.

The current domain rules are:

- Every residence has both a start and an end date. Ongoing or open-ended residences are not supported.
- Each date has `day` or `month` precision. Year-only dates are not accepted.
- A city must belong to the selected country.
- Residence periods may overlap, but the user must explicitly confirm any `certain` or `possible` overlap.
- Overlap checks compare the proposed period with all of the user's other residences, regardless of location.
- Creating, changing, or deleting a residence does not modify visits, Trips, or wishlist entries.
- A city residence contributes to `Lived` for both the city and its parent country. A country-only residence does not imply residence in any particular city.

The backend enforces these rules independently of frontend validation.

### Persistence model

The `Residence` model uses the following fields:

| Field | Type | Meaning |
| --- | --- | --- |
| `id` | UUID | Residence identifier |
| `user_id` | UUID | Owner |
| `portable_id` | UUID | Stable identity for personal data transfer |
| `country_code` | String(2) | Required country reference |
| `city_id` | Nullable integer | Optional city reference |
| `started_on` | Date | Canonical start date |
| `started_on_precision` | String(5) | `day` or `month` |
| `ended_on` | Date | Canonical end date |
| `ended_on_precision` | String(5) | `day` or `month` |
| `note` | Nullable string | Optional plain-text note, up to 1000 characters |
| `created_at` | DateTime | Creation timestamp |
| `updated_at` | DateTime | Last modification timestamp |

The model uses `TimestampMixin` and `PortableIdentityMixin`. Portable identities are unique within each user’s residence records and are preserved through personal data export and import. The residence schema introduced by migration `84549e88230a_add_historical_residences.py` records these foreign-key deletion policies:

| Reference | On delete |
| --- | --- |
| `user_id` to `users.id` | `CASCADE` |
| `country_code` to `countries.code` | `RESTRICT` |
| `city_id` to `cities.id` | `RESTRICT` |

The migration also defines `ix_residences_user_country` and `ix_residences_user_city`. Database constraints cover required boundaries, date precision, canonical storage, and ordering. Overlapping residence periods are not prohibited by a database uniqueness constraint; the confirmation workflow handles them.

The model and original migration are located at `backend/app/models/residence.py` and `backend/migrations/versions/84549e88230a_add_historical_residences.py`. See [Database Architecture](../architecture/database.md) for shared persistence conventions.

## Date precision

A residence may begin in a known month and end on an exact day. Its two boundaries do not have to use the same precision.

| Input | Supported | Interpretation |
| --- | --- | --- |
| Day | Yes | Exact calendar day |
| Month | Yes | Month known, day unknown |
| Year | No | Insufficient precision for a residence |
| Missing start or end | No | Incomplete period |

A month-precision boundary is stored as the first day of the month **plus** a `month` precision value. The stored day is a canonical representation, not a claim that the user moved on that date.

API responses and edit forms must retain the precision value. Validation applies to the complete resulting period, including after a PATCH request merges with the existing record. The domain normalizes month boundaries and rejects unsupported precision and impossible temporal ranges. Database constraints enforce canonical storage.

## Overlapping residences

A user might have lived in two places during the same period. Rather than silently changing dates or rejecting every overlap, BeenAround distinguishes between overlaps that definitely occur and those that may occur because a date is imprecise.

The domain helper `classify_residence_overlap()` uses these results:

| Classification | Meaning | Action |
| --- | --- | --- |
| `certain` | The periods definitely intersect | Ask for confirmation |
| `possible` | They may intersect, depending on unknown days | Ask for confirmation |
| `None` | No overlap | No confirmation needed |

For example, one residence ending in `2025-06` and another starting on `2025-06-15` may overlap. The month-only end date does not establish the move-out day.

Overlap detection checks every other residence owned by the user, including records in different countries. When editing a residence, the target record itself is excluded from the comparison. Neither the server nor the client automatically shortens, extends, splits, or merges periods.

### Confirmation flow

1. The user submits a residence creation or update request.
2. The backend validates the destination, dates, and ownership, then checks existing residences.
3. If the proposed period overlaps, the API returns `409 Conflict` with code `RESIDENCE_PERIOD_OVERLAP`. The response identifies the requested state and the full set of overlapping residences, including each classification.
4. The frontend shows the conflicts and offers Cancel and Save Anyway actions.
5. If the user confirms, the client resends the requested operation with `overlap_confirmation`.
6. Before writing, the backend checks that the confirmation still describes the requested state and current conflicts.

Canceling leaves the records unchanged. Confirmation applies to the specific operation the user reviewed; it is not permission to accept future overlaps without asking.

The confirmation includes the requested residence state and the overlapping records' destinations, dates, precisions, and classifications. On update, it also includes the expected original target state. The backend compares confirmation contents without depending on the order of overlapping records, and rejects duplicate confirmation entries.

### Stale confirmation

A confirmation becomes stale if the proposed dates change, the target’s destination or date state changes, or another residence changes the overlap set before the write.

The backend rejects the outdated confirmation using `RESIDENCE_OVERLAP_CONFIRMATION_STALE`. The frontend discards the pending confirmation, displays the error and keeps the form open. The user can submit again to obtain a fresh proposal if overlaps still exist. No stale confirmation is retried automatically.

The relevant schema types are `ResidenceDateState`, `ResidenceRequestedState`, `ResidenceOverlapState`, `ResidenceTargetState`, and `ResidenceOverlapConfirmation`. Their exact serialized fields are defined in `backend/app/schemas/residences.py`.

### Transaction boundary

Overlap confirmation depends on the records read remaining consistent until the change is written. Residence writes therefore use the SQLite write-transaction strategy described in [Database Architecture](../architecture/database.md).

`sqlite_write_session()` opens a dedicated connection and executes `BEGIN IMMEDIATE` before application reads. It then creates a SQLAlchemy session, flushes and commits successful work, and rolls back on failure. A regular request session does not reserve this write lock in advance.

This protects the check-and-write sequence when cooperating writers follow the same protocol. It does not eliminate all SQLite contention or provide general optimistic locking for unrelated PATCH operations.

## REST API

Residence routes are registered under `/api/v1` and require authentication.

| Method | Path | Purpose | Success |
| --- | --- | --- | --- |
| `GET` | `/api/v1/residences` | List owned residences | `200` |
| `GET` | `/api/v1/residences/{residence_id}` | Read an owned residence | `200` |
| `POST` | `/api/v1/residences` | Create a residence | `201` |
| `PATCH` | `/api/v1/residences/{residence_id}` | Update a residence | `200` |
| `DELETE` | `/api/v1/residences/{residence_id}` | Delete a residence | `204` |

Request and response types include `ResidenceCreate`, `ResidenceUpdate`, `ResidenceResponse`, and `ResidenceListResponse`.

The authenticated user determines ownership. Clients cannot choose another owner by supplying a `user_id`.

### PATCH behavior

An omitted field retains its value. Sending `city_id: null` clears the optional city. Required fields cannot be set to null. A change to either date boundary must include the corresponding precision, and the server validates the merged period as a whole. Destination or date updates check the complete resulting period for overlaps, even if an overlap was previously accepted. A note-only update skips overlap confirmation. An empty PATCH, confirmation-only PATCH, or confirmation accompanying only a note change is rejected.

Notes are trimmed; empty or whitespace-only notes become null. Explicit `note: null` clears a note, while omission preserves it. Both creation and update enforce a maximum length of 1000 characters. Unknown request fields are rejected.

The list response contains `items` and `total`. Each residence response contains its internal ID, country code, optional city ID, both date boundaries and precisions, note, and creation and modification timestamps. Owner and portable identifiers are not exposed by these CRUD responses.

### Errors

| Status | Meaning |
| --- | --- |
| `401` | Authentication required or invalid |
| `404` | Residence is missing or inaccessible, or a referenced destination is not found as handled by the endpoint |
| `409` | Residence overlap requires confirmation, or an approval is stale |
| `422` | Invalid input or domain data |

The frontend should interpret residence-specific conflict codes rather than treating every `409` as an overlap. See [API Design](../architecture/api-design.md) for shared error conventions.

## Backend structure

Residence behavior is split across the following modules:

| Module | Responsibility |
| --- | --- |
| `app/api/residences.py` | Authenticated HTTP routes and error mapping |
| `app/schemas/residences.py` | Request, response, and confirmation schemas |
| `app/domain/residences.py` | Residence periods, validation, and overlap classification |
| `app/services/residences.py` | Destination resolution and overlap-confirmation logic |
| `app/services/residence_writes.py` | Transactional create, update, and delete operations |
| `app/repositories/residences.py` | Owner-scoped persistence operations |
| `app/models/residence.py` | SQLAlchemy model |

Domain rules should remain in the domain and service layers, not be reimplemented in routers or repositories. For the general layering approach, see [Backend Architecture](../architecture/backend.md).

## Flutter integration

The residence feature is organized under `frontend/lib/features/residences/` with application, data, domain, and presentation areas. The application uses `ResidencesCubit` to load and refresh residence data used by Explore.

### Explore and destination details

Explore derives its destination states from separate sources:

| Source | Display state |
| --- | --- |
| Country and city visits | `Been` |
| Residences | `Lived` |
| Wishlist entries | `Wish` |

A country is `Lived` if the user has a country-level residence there or a residence in one of its cities. A city is `Lived` only when it has a city-specific residence.

A city can therefore display all three states. Removing its last visit must not remove `Lived` or `Wish`:

```text
Before: 1 visit · Lived · Wish
After:           Lived · Wish
```

A failed residence request must not be treated as proof that the user has no residences. The residence state supports its own error and retry behavior, including `ResidencesCubit.refresh()`.

### Application state and repository

`ResidencesCubit` loads the authenticated user's history through `ResidenceRepository`. It retains existing records during loading and failure, exposes immutable successful results, and uses request generations to ignore outdated responses and responses after disposal. `ResidencesState` derives distinct lived countries and cities, destination-specific periods, and direct country residences separately.

`ApiResidenceRepository` implements the five CRUD operations through the shared authenticated API client. `ResidenceInput` and `ResidenceChanges` serialize month boundaries using the first day of the month. Explicit update flags distinguish omitted notes and city IDs from null values. The repository translates recognized overlap conflicts into `ResidenceOverlapRequired` and `ResidenceOverlapStale`; malformed proposals are not offered for confirmation.

`SaveResidenceCubit` retains the original input or changes together with the pending proposal. `confirmOverlap()` resubmits that operation rather than reading new form values. New submissions discard previous proposals; stale confirmations and failed retries clear the pending state. `DeleteResidenceCubit` validates the identifier and coordinates deletion. Both mutation Cubits prevent duplicate in-flight submissions and repeated successful operations until reset, and guard against emissions after disposal.

### Creating a residence

The Add Destination workflow exposes `Lived` alongside `Been` and `Wish`. The user selects a country or city, supplies both dates using day or month precision, and optionally enters a multiline note. `AddDestinationLivedForm` is shared with the edit dialog and limits note input to 1000 characters. Missing dates are highlighted on submission; the backend validates the resulting interval.

`AddDestinationSheet` builds a `ResidenceInput` from the selected destination and form values. Successful creation reports a residence registration and closes the form. It does not create visits or Trip associations. The post-registration workflow can offer removal of a matching wishlist entry, but removal requires a separate user decision.

### Reviewing overlaps

`ResidenceOverlapConfirmationDialog` displays the requested period and every conflicting residence, including its country code, optional city ID, date precision and overlap classification. The dialog requires an explicit Cancel or Save Anyway decision and cannot be dismissed by tapping outside or using normal back navigation.

Cancel discards the proposal without another write. Save Anyway submits the original operation and exact confirmation snapshot. A successful response closes the form. A stale response or other failure leaves it open with an error; a subsequent submission can request a new proposal. Changing dates or notes invalidates a pending proposal.

### Managing existing residences

`showResidences()` opens a scrollable bottom sheet using the existing `ResidencesCubit`. Country details include both direct country residences and city residences in that country; city details include only the selected city's periods. Records are sorted by stored start date descending, with localized day or month labels and optional notes. Failed loads display an error and Retry action.

The adaptive record actions menu opens edit or delete dialogs. `showEditResidence()` initializes the shared date and note form from the selected record, submits only changed boundaries and notes, and disables saving when nothing has changed. Although the API supports changing country and city, this dialog does not expose destination editing. Date changes use the same explicit overlap workflow as creation.

`showDeleteResidence()` asks for confirmation before deleting a period, using a Cupertino alert on native iOS and a Material alert elsewhere. The dialog explains that visits, Trips and wishlist entries remain unaffected. Successful editing or deletion refreshes the shared residence history. Failed operations retain the dialog and expose an error.

## Integration with other features

| Feature | Residence behavior |
| --- | --- |
| [Countries](countries.md) | `Lived` may come from a country residence or a residence in one of its cities; it does not add a `CountryVisit`. |
| [Cities](cities.md) | `Lived` requires a city-specific residence; country-only residences do not mark cities as lived in. |
| [Explore](explore.md) | Combines `Been`, `Lived`, and `Wish` without merging their underlying records. |
| [Map](map.md) | Displays lived-in destinations without creating records from map selection. |
| [Statistics](statistics.md) | Uses residence data for relevant exploration metrics, without increasing explicit visit counts. |
| [Wishlist](wishlist.md) | Entries remain independent; successful residence registration can offer explicit removal of a matching entry. |
| [Personal Data Export](personal-data-export.md) and [Import](personal-data-import.md) | Preserve portable identity, destination, dates, precision, notes and timestamps. Import uses its own preview and conflict rules. |
| [Trips](trips.md) | Residence records remain independent; the documented Trip association tables cover country visits, city visits, and flights, not residences. |

For unique country exploration counts, visits and residences contribute to a set of destinations: multiple residences in one country do not count as multiple countries. City exploration uses explicit city visits and city-specific residences. A country-only residence does not establish any visited or lived-in city.

Annual travel-activity metrics may use different inputs. In particular, an annual first-visit measure should not silently treat a residence as an explicit visit. Each metric's source records are defined in [Statistics](statistics.md).

## Authorization and privacy

Residence reads and writes are scoped to the authenticated user. Another user's residence ID must not grant access or reveal their residence history. Overlap responses must list only the requesting user's own records.

The backend validates geographic references and dates, regardless of frontend behavior. Web and native clients use the application's shared authentication mechanisms; residences do not have a separate login or session system.

See [Security](../architecture/security.md) and [Authentication Architecture](../architecture/authentication.md).

## Testing

Residence tests cover model constraints, date semantics, authorization, overlap confirmation, and concurrent writes. The residence-specific backend test modules include:

| Module | Focus |
| --- | --- |
| `tests/test_residence_model.py` | Foreign keys, constraints, and model behavior |
| `tests/test_residence_domain.py` | Normalization and overlap classification |
| `tests/test_residences_repository.py` | CRUD, ownership, and rollback |
| `tests/test_residence_schemas.py` | Create, PATCH, and confirmation validation |
| `tests/test_residences_service.py` | Overlap sets and stale confirmations |
| `tests/test_residence_writes.py` | Transactional writes |
| `tests/test_residences_api.py` | Authenticated API responses |
| `tests/test_residence_concurrency.py` | Concurrent overlap decisions |

Important regression cases include:

- Create country-only and city-specific residences with valid geographic references.
- Preserve day/month precision through persistence, API responses, and edits; reject year-only and open-ended intervals.
- Detect overlaps across destinations and distinguish `certain` from `possible`.
- Return `409` for an unconfirmed overlap; accept an exact confirmation and reject stale or duplicate confirmations.
- Keep omitted PATCH fields and allow `city_id: null` while rejecting invalid intervals.
- Create, update and clear notes, including note-only changes to overlapping residences without reconfirmation.
- Prevent cross-user reads, updates, and overlap disclosure.
- Prevent unconfirmed overlaps in concurrent cooperating writes.
- Keep visits, wishlist entries, and Trips unchanged when residences change.
- Maintain `Lived` after the last explicit visit is deleted and preserve the distinction in Map and Statistics.
- Keep failed residence loading distinct from an empty result.

Flutter tests under `test/features/residences/` cover domain serialization, overlap parsing, repository error mapping, load generations, retained data, explicit confirmation, stale proposals, and deletion guards. Explore widget tests cover required dates, restricted precision, country and city creation, overlap cancellation and acceptance, optional wishlist removal, residence-only destinations, and refresh failures.

See [Testing](../development/testing.md) for broader testing conventions.

## Current limits

The current domain does not support open-ended residences or year-only dates. The overlap-confirmation mechanism does not act as a general record-version or ETag system, and SQLite write contention remains possible.

The current documented Trip association model does not include residences. Destination changes are supported by the API but not the current edit dialog. Overlap cards show catalog identifiers rather than resolved destination names. The overlap snapshot excludes notes and timestamps; it is not a general concurrency version.

## Related diagrams

Two diagrams are planned for the Draw.io documentation set: a structural view of `Residence` and its geographic references, and a sequence diagram for the overlap-confirmation workflow. Editable `.drawio` sources and SVG exports will be added under [`docs/diagrams/`](../diagrams/README.md) when diagram work resumes.
