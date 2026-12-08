# Trips

Trips organize independent travel records into journeys. A Trip can be created before or after its associated visits and flights, and can remain empty. Its dates describe the journey rather than constrain membership.

## Ownership and persistence

Each Trip belongs to one user. Country visits, city visits and flights can belong to several Trips or none. Deleting a Trip removes its association rows without deleting the associated records. Linking a city visit does not implicitly link its parent country visit. Membership never changes the dates of either record.

The `Trip` model in `app/models/trip.py` stores:

| Field | Meaning |
| --- | --- |
| `id` | Internal UUID |
| `portable_id` | Stable identity for personal data export and import, unique within the owner |
| `user_id` | Owner, referencing the user with cascading deletion |
| `name` | Required name, up to 160 characters |
| `description` | Optional description, up to 5,000 characters at the API boundary |
| `started_on`, `ended_on` | Independently optional calendar dates |
| `started_on_precision`, `ended_on_precision` | Precision of each supplied boundary |
| `created_at`, `updated_at` | Maintenance timestamps |

Duplicate names are allowed. A name alone is sufficient to create a Trip. The three membership tables (`TripCountryVisit`, `TripCityVisit`, `TripFlight`) represent explicit relationships, not copies of travel records. Residences and wishlist entries do not have Trip membership relationships.

See [Database Architecture](../architecture/database.md), [Independent Travel Records](../decisions/0001-independent-travel-records.md) and [Explicit Trip Associations](../decisions/0002-explicit-trip-associations.md).

## Dates

`app/domain/trip_dates.py` validates optional date ranges using the shared partial-date rules. Either boundary may be absent. A supplied date must have a precision; the create schema defaults supplied dates to day precision when precision is omitted.

| Precision | Canonical storage | Possible calendar dates |
| --- | --- | --- |
| Day | YYYY-MM-DD | That day |
| Month | YYYY-MM-01 | First through last day of the month |
| Year | YYYY-01-01 | January 1 through December 31 |

Canonical dates are storage representations, not assertions about unknown days or months. When both boundaries exist, the earliest possible start must not exceed the latest possible end. Overlapping uncertain boundaries are valid.

PATCH resolves changes against the persisted boundaries:

- Omitted date and precision fields preserve the current boundary.
- An explicit null date clears the date and its precision; a non-null precision alongside a null date is invalid.
- A replacement date without an explicit precision uses day precision.
- Precision cannot be cleared independently or supplied without an existing date.
- Reducing precision without replacing the date is allowed. Increasing precision requires a new date.
- The complete resulting range is validated before persistence.

### Temporal status

Flutter derives status from `resolveTripStatus` in `trip_status.dart`, using the current local calendar day. Status is not a persisted field.

| Status | Condition |
| --- | --- |
| Upcoming | Earliest possible start is after today |
| Completed | Latest possible end is before today |
| Ongoing | Both boundaries exist, latest possible start is on or before today, and earliest possible end is on or after today |
| Undated | Available information does not establish any of the preceding states |

The start and end days are inclusive. An uncertain current-month journey may be labelled Dates unknown even when both boundaries are supplied. A missing end does not imply an ongoing journey.

## REST API

All routes below are relative to `/api/v1` and require authentication. The owner is derived from the authenticated user, not the request payload.

| Method | Path | Successful response |
| --- | --- | --- |
| GET | `/trips` | 200, list envelope with items and total |
| POST | `/trips` | 201, created Trip |
| GET | `/trips/{trip_id}` | 200, Trip |
| PATCH | `/trips/{trip_id}` | 200, updated Trip |
| DELETE | `/trips/{trip_id}` | 204, no body |

Create and update schemas reject unknown fields. Names are trimmed and cannot be blank; descriptions are trimmed and empty descriptions become null. PATCH supports partial changes, including explicit removal of optional fields. Invalid payloads or date changes return 422. Missing or foreign-owned Trip identifiers return 404. Malformed UUID path parameters fail request validation.

Responses expose the internal identifier, editable metadata, date precision and timestamps. Portable identities belong to the personal data transfer format rather than the ordinary Trip representation.

`app/api/trips.py` delegates writes to `app/services/trips.py`. Creation, update and deletion run inside `sqlite_write_session`, acquiring a SQLite write reservation before mutation. Update loads the owned Trip, resolves date changes against the current state and persists the resulting fields in the same transaction. Invalid updates leave the existing Trip unchanged. `TripRepository` handles persistence; the domain module handles date validation.

The country and city Trip lookup routes expose explicit membership from the destination perspective. Country lookup includes direct country visits and associated city visits in that country; city lookup requires a city visit association. Dates alone do not establish membership. Nested association endpoints are documented in [Trip Associations](trip-associations.md).

## Trips destination

`TripsPage` creates a page-scoped `TripsCubit` and loads the user's Trips. The list supports pull-to-refresh, name search using a trimmed case-insensitive substring, and All, Upcoming, Ongoing and Completed filters. Undated Trips remain accessible under All. Filtering is local and preserves repository order. The displayed count reflects the filtered list.

Initial loading shows a progress indicator. Refresh retains existing Trips, with a linear progress indicator; failures retain available records and expose Retry. Empty history and no matching results have distinct messages.

`TripCard` shows the name, optional description, precision-aware dates, temporal status and edit/delete actions. Opening a card navigates through `openTripDetails`, which forwards the required repositories to the new route. The list refreshes on return from details and after successful edits, creation or deletion.

## Creating and editing

`showTripFormDialog` uses a 520-pixel-wide dialog at screen widths of at least 800 pixels, with height set to 85% of the screen. On smaller screens it uses a 94%-height modal sheet with keyboard inset handling. Outside dismissal and sheet dragging are disabled.

The form contains a required name, optional description and two independently clearable partial-date fields. Editing initializes these fields from the existing Trip and does not expose membership controls or require destination repositories. Creation additionally exposes country and city visit selectors; flights are managed after creation in Trip Details.

`TripInput` validates trimmed text and the possible date range, normalizes partial dates and serializes all editable fields. Unlike a sparse backend PATCH, the Flutter edit operation sends the complete editable representation, including null values to clear optional fields.

### Selecting visits during creation

Users can select existing visit occurrences or create new country and city visits through the contextual destination picker. Each record type has its own selected-ID set. Manual selections and suggestions use the same sets, and selected records can be removed before submission without deleting the underlying visits.

New visits are persisted independently when registered, even if the user subsequently cancels the picker or Trip form. They are not provisional Trip-owned records.

The form loads selected visit details separately for countries and cities, with request-generation checks, loading indicators and retry actions. Missing metadata produces fallback labels rather than silently dropping the selection.

### Date-based suggestions

`trip_date_compatibility.dart` compares two complete partial-date ranges. Both boundaries of each range must be present. Impossible ranges and missing boundaries return `none`.

| Compatibility | Rule |
| --- | --- |
| `none` | Widest possible intervals are disjoint, or information is insufficient or invalid |
| `match` | Each latest possible start is on or before the other earliest possible end |
| `possible` | Overlap is possible but not guaranteed by the known boundaries |

Touching calendar days count as overlap. Compatibility is not a containment requirement or an authorization rule.

During Trip creation, the first valid complete date range triggers concurrent loading of countries, country visits and city visits. The resulting future is retained for the form lifetime. Suggestions are recalculated against the current dates and exclude selected IDs. Clearing a boundary hides suggestions. Loading failures are not displayed in the inline suggestion area; manual selection remains available.

`trip_visit_suggestions.dart` orders compatible visits by match strength and then record ID. In the opposite direction, `trip_suggestions.dart` suggests Trips for a newly registered visit, excludes supplied existing association IDs, and orders by match strength, case-insensitive Trip name and ID. Both helpers are pure calculations and perform no writes. Users explicitly choose every association.

### Saving and partial success

`SaveTripCubit.createWithVisits` validates input, deduplicates selected IDs and creates the Trip first. It then submits country visit associations followed by city visit associations, sequentially. Successful requests are removed from the pending lists.

Trip creation and association requests are separate transactions. A failed association stops the remaining sequence and preserves the created Trip and unconfirmed IDs in `partialFailure`. Retry submits only pending associations using the existing Trip ID. Finish closes the form with a successful persistence result even if links remain outstanding. Back navigation also preserves this result once the Trip exists.

The form disables editing and dismissal during submission. Once a Trip exists, it replaces the editable form with the association progress/recovery section. A successful operation closes the form and triggers the caller's refresh. Pending associations are held in memory, not a durable retry queue; users can manage missing links later in Trip Details.

## Trip Details

`TripDetailsPage` owns separate `TripDetailsCubit` and `TripAssociationsCubit` instances, both loaded for the requested ID. Metadata and membership therefore have independent request states.

The page displays name, localized precision-aware date range, status, optional description, overview and separate visit and flight sections. The content is constrained to 900 pixels. Initial metadata errors expose Retry; refresh errors retain the previous Trip and display a banner. Editing refreshes metadata without changing membership. Successful deletion returns to the preceding route.

`TripOverviewSummary` appears once association data has loaded. It counts distinct country codes from directly associated country visits, distinct city IDs from associated city visits, and individual associated flights. A city-only association does not increase this particular country metric. This differs from country aggregation in Trip statistics, which also considers countries represented by associated city visits.

Membership selection, contextual flight creation, unlink confirmation and association recovery are covered in [Trip Associations](trip-associations.md). Flight details reuse the Flights feature.

## Deletion

`showDeleteTripDialog` uses Cupertino confirmation on native iOS and Material confirmation elsewhere. It explicitly states that associated travel records survive deletion. The dialog blocks duplicate requests and dismissal while deleting, displays errors with retry available, and returns true only after successful deletion. The backend removes the owned Trip and its membership rows, not its visits or flights.

## Flutter structure

The feature lives in `lib/features/trips/`.

| Component | Responsibility |
| --- | --- |
| `Trip`, `TripInput` | Read model and validated editable representation |
| `TripRepository`, `ApiTripRepository` | CRUD and destination-specific Trip lookup |
| `TripsCubit` | List loading, refresh and retained error state |
| `TripDetailsCubit` | Individual Trip loading and refresh |
| `SaveTripCubit` | Save coordination and partial association recovery |
| `TripAssociationsCubit` | Membership state and operations |
| `trip_status.dart` | Partial-date bounds and temporal status |
| `trip_date_compatibility.dart` | Advisory overlap calculation |
| `trip_suggestions.dart`, `trip_visit_suggestions.dart` | Ranked suggestions |
| `open_trip_details.dart` | Navigation and repository forwarding |

The remote repository uses authenticated REST requests, validates non-empty Trip IDs and URI-encodes them, validates country codes and positive city IDs for lookup, and maps Dio errors through the shared error mapper. The read model requires consistent date/precision pairs and canonical month/year dates. List results are immutable. List and detail Cubits use request generations to ignore superseded responses and retain previously loaded content during refresh or failure.

## Integration with other features

Explore retains all independent travel records regardless of membership. Associations do not change Been, Lived or Wish status. Airport transit does not establish a country visit.

[Statistics](statistics.md) includes implemented Trip overview, records and insights endpoints. Global travel counts do not multiply records by the number of Trips containing them. Trip-specific metrics use explicit membership and have their own aggregation rules.

[Personal Data Export](personal-data-export.md) and [Personal Data Import](personal-data-import.md) preserve Trip portable identities and explicit associations. Import does not infer membership from compatible dates.

## Automated coverage

Backend coverage is organized in `test_trip_dates.py`, `test_trip_model.py`, `test_trip_schemas.py` and `test_trips_api.py`. Tests cover optional and partial dates, normalization, invalid ranges, precision changes, duplicate names, owner isolation, anonymous rejection, mobile CRUD and invalid updates without mutation.

Flutter domain tests cover JSON parsing, canonical dates, input validation, status boundaries and compatibility. Application tests cover ranked suggestions, excluded IDs, duplicate submission protection, partial failure and retry without recreating a Trip. Presentation tests cover creation and editing, contextual visit creation and cancellation, list search, navigation, narrow layouts, keyboard navigation, overview counts and adaptive deletion confirmation.

Association-specific tests and the Slidable accessibility regression are documented in [Trip Associations](trip-associations.md). See [Testing](../development/testing.md) for execution guidance.

## Scope boundaries

Shared Trips, collaborative authorization, a persisted activity timeline, itinerary planning and Trip-specific planned destination records are not implemented as part of this feature. Automatic membership is deliberately excluded. Existing Trip statistics are implemented; future enhancements should preserve the distinction between historical records and journey organization.
