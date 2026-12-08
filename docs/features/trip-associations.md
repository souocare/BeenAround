# Trip associations

Trips organize existing country visits, city visits and flights without owning or duplicating them. Membership refers to an individual record, not a destination or route. A record can belong to several Trips or none.

For Trip metadata, creation and date compatibility, see [Trips](trips.md).

## Membership and persistence

| Model | Table | Composite primary key |
| --- | --- | --- |
| `TripCountryVisit` | `trip_country_visits` | `trip_id`, `country_visit_id` |
| `TripCityVisit` | `trip_city_visits` | `trip_id`, `city_visit_id` |
| `TripFlight` | `trip_flights` | `trip_id`, `flight_id` |

Each table contains two UUID foreign keys, both with `ON DELETE CASCADE`. The composite primary key prevents duplicate memberships; a separate index on the record ID supports reverse lookups. The association rows have no independent identity, timestamps or owner column. Ownership is derived from the linked records and enforced by the application service.

All three relationships are many-to-many. Residences and wishlist entries do not participate in this model. A city visit's optional relationship to a country visit is independent of Trip membership.

| Operation | Result |
| --- | --- |
| Associate a record | Create a membership without modifying the record |
| Repeat an association | Preserve the existing membership |
| Remove from Trip | Delete only the selected membership |
| Delete Trip | Cascade deletion of its memberships, preserving travel records |
| Delete visit or flight | Delete the record and cascade its memberships across Trips |
| Edit record or Trip | Preserve memberships |

Associating a city visit does not associate its parent country visit. Associating a flight does not create visits or mark airport countries as visited. Date compatibility is advisory, not a membership constraint. Changing dates does not invalidate existing memberships.

## Backend

| Component | Responsibility |
| --- | --- |
| `app/api/trip_associations.py` | Authenticated REST endpoints and HTTP error mapping |
| `app/schemas/trip_associations.py` | Association request and response contracts |
| `app/services/trip_associations.py` | Ownership checks and transaction boundaries |
| `app/repositories/trip_associations.py` | Queries, inserts and removal of association rows |
| `app/models/trip_country_visit.py`, `trip_city_visit.py`, `trip_flight.py` | Database relationships |

### Authorization and transactions

Every endpoint requires `CurrentApiUser`. The service resolves the Trip within the authenticated user's scope. For additions and removals, it also resolves the referenced visit or flight within that scope. Missing and foreign-owned resources produce the same resource-specific 404 response.

Writes use `sqlite_write_session`, which acquires an SQLite write reservation with `BEGIN IMMEDIATE`. Both ownership checks and the association mutation occur within that transaction. The repository does not commit independently.

Insertion uses SQLite `ON CONFLICT DO NOTHING` against the composite primary key. The affected row count distinguishes a newly created association from an existing one. This makes repeated additions safe without relying on a client-side duplicate check.

Removal targets the exact pair of IDs. A missing membership raises `TripAssociationNotFound`; removal is not treated as successful when the row is absent.

Listings first authorize the Trip, then query associated records with an additional record-owner predicate. This prevents a malformed cross-user association from exposing another user's records. The three lists are separate requests, not a shared transactional snapshot.

### API contract

All paths below are relative to `/api/v1`.

| Method | Path | Success |
| --- | --- | --- |
| GET | `/trips/{trip_id}/country-visits` | 200 |
| POST | `/trips/{trip_id}/country-visits` | 201 new, 200 existing |
| DELETE | `/trips/{trip_id}/country-visits/{visit_id}` | 204 |
| GET | `/trips/{trip_id}/city-visits` | 200 |
| POST | `/trips/{trip_id}/city-visits` | 201 new, 200 existing |
| DELETE | `/trips/{trip_id}/city-visits/{visit_id}` | 204 |
| GET | `/trips/{trip_id}/flights` | 200 |
| POST | `/trips/{trip_id}/flights` | 201 new, 200 existing |
| DELETE | `/trips/{trip_id}/flights/{flight_id}` | 204 |

POST accepts exactly one UUID field: `country_visit_id`, `city_visit_id` or `flight_id`, depending on the endpoint. Extra fields are forbidden. For example:

```json
{"country_visit_id": "550e8400-e29b-41d4-a716-446655440000"}
```

Both successful visit POST responses contain `trip_id` and `visit_id`. Flight POST responses contain `trip_id` and `flight_id`. DELETE has no response body.

GET returns an unpaginated `{items, total}` envelope. Country and city visits are ordered by `created_at` descending, then ID descending. City visit responses include city name, country code and country name from the shared catalogs. Flights are ordered by departure date, departure time and ID ascending, using `FlightResponse` rather than the detail response with calculated timing.

Malformed UUIDs or invalid request bodies return 422. Unauthenticated requests are rejected by the authentication layer. Missing or inaccessible Trips, records and missing memberships return 404. There is no bulk association endpoint or date-overlap validation.

### Reverse lookups

`GET /countries/{country_code}/trips` includes Trips with explicit country visits or city visits in that country. `GET /cities/{city_id}/trips` includes Trips with explicit visits to that city, not country-only memberships. Results deduplicate Trips and exclude cross-user relationships. Neither lookup infers membership from dates.

## Flutter implementation

`TripAssociationRepository` defines list, add and remove operations for each record type. `ApiTripAssociationRepository` implements the authenticated REST calls, trims identifiers, rejects empty identifiers and URI-encodes path components. It parses the `items` array into immutable lists, preserves server ordering and maps Dio failures through `ApiErrorMapper`. The response `total` is not used.

### Association state

`TripAssociationsCubit` is scoped to one Trip ID. Its state holds the three collections, `hasLoaded`, loading and mutation flags, and separate load and mutation errors.

Loading starts all three requests concurrently using `Future.wait`. A complete successful load replaces all collections, including empty results. Failure preserves the previous collections; a partial response does not replace just one collection. Request generations prevent obsolete responses from overwriting newer state or emitting after closure.

A mutation invalidates older loading requests and prevents another mutation from starting. External refreshes are ignored during mutation. A successful individual mutation reloads all three collections. A failed individual mutation retains the previous state and reports the error. Manual refresh clears an earlier mutation error only when the refresh succeeds.

Batch additions deduplicate selected IDs while preserving selection order, submit requests sequentially and stop on the first failure. They reload associations even after partial failure, then report how many requests completed. Previously successful writes are not rolled back. Closing the Cubit prevents further requests in the batch but does not undo completed writes.

## User workflows

### Selecting existing records

Trip Details exposes separate Countries, Cities and Flights sections. Each has an Add action and its own empty state. Already-associated record IDs are excluded from the corresponding picker.

The visit picker supports multiple selections, search by destination metadata and initially selected IDs. Repeated visits to the same destination remain separate choices. Country labels fall back to ISO codes when catalog metadata is missing. Refresh reconciles selected IDs with available records and excludes stale or already-associated IDs.

The flight picker supports multiple selections, filtering loaded flights and pagination in batches of 50. Selection is returned as a list of IDs only when confirmed. Both picker types return null on cancellation and support adaptive dialog or bottom-sheet presentation.

### Creating records from a picker

Country and city pickers can open the contextual destination registration workflow through `showAddDestinationWithResult`. The saved visit ID is returned to the picker. Flight creation uses `showAddFlightWithResult`, returning the persisted Flight. Newly created records are selected in the picker; existing selections are preserved.

Creating a record is not the same as associating it. The picker confirmation triggers the association requests. Canceling the picker or deselecting a newly created record leaves that record in personal travel history. A failed association can be retried using the existing record rather than creating another one.

### Removing memberships

Visit cards offer an explicit remove button. `TripAssociationSlidable` also provides swipe actions, accessible custom semantics actions and a desktop/Web popup menu. A full swipe requests confirmation rather than dismissing the record optimistically. The wrapper guards against overlapping removal requests through its own actions.

The swipe and menu labels currently say Delete, but the confirmation explains that only the association is removed. Visit confirmation states that the visit remains in travel history; flight confirmation states that the flight remains in Explore. Canceling performs no mutation.

Associated flight cards open the shared Flight Details workflow. Returning after an update or global deletion triggers an association refresh. Merely viewing a flight does not.

### Display and counts

`TripAssociatedVisitsSection` displays the shared initial loading and error states, refresh progress, mutation progress and retry controls. It loads country names once per widget lifetime and falls back to codes. Dates respect day, month and year precision, with fallback labels for missing boundaries.

`TripAssociatedFlightsSection` waits for the first complete association load. It uses the shared `FlightCard` and a `FlightCatalogResolver`, retaining a metadata future keyed by the sorted set of referenced airport and airline IDs. Missing metadata does not prevent rendering the flight record.

Section counts represent associated records. `TripOverviewSummary` instead counts distinct country codes from explicit country visits, distinct city IDs from city visits and all associated flight records. A city-only membership does not increase the country summary count. Neither the summary nor the flight section appears before a complete initial load.

## Suggestions and partial success

Date-aware suggestions can help users select Trips for visits or visits for Trips. They respect partial date precision and remain optional. See [Trips](trips.md) for the matching rules. The association service accepts explicitly selected records regardless of compatibility.

Record creation and membership creation are separate persistence operations. A saved Trip, visit or flight remains saved if a subsequent association fails. Batch additions can therefore leave a partially populated Trip. Retry missing links using the existing IDs; repeated POST requests do not create duplicate memberships.

If a request times out after the server commits, the client may not know whether the membership changed. A manual refresh reconciles the displayed state. Individual failed mutations do not automatically reload, whereas batch additions attempt reconciliation after either success or failure.

## Tests

Backend coverage is provided by `tests/test_trip_associations_api.py` and `tests/test_trip_flight_repository.py`. The test cases cover authentication, ownership, cross-user filtering, duplicate additions, multiple Trip memberships, removal, cascade behavior, invalid payloads, reverse geographic lookups, flight ordering and database constraints.

Flutter coverage includes:

| Test module | Coverage |
| --- | --- |
| `trip_associations_cubit_test.dart` | Loading, retained state, stale requests, mutation guards, sequential batches and partial failure |
| `api_trip_association_repository_test.dart` | REST paths, payloads, parsing, immutable lists, validation and error mapping |
| `trip_visit_picker_dialog_test.dart` | Search, exclusion, selection, contextual creation, refresh recovery and adaptive presentation |
| `trip_flight_picker_dialog_test.dart` | Filtering, pagination, selection, creation and cancellation |
| `trip_associated_visits_section_test.dart` | Independent sections, repeated visits, precision-aware dates, contextual creation and removal |
| `trip_associated_flights_section_test.dart` | Shared flight cards, navigation, refresh, creation and removal |
| `trip_association_slidable_test.dart` | Swipe, desktop controls, confirmation callbacks and overlapping removal guards |

See [Testing](../development/testing.md) for the project-wide testing strategy.

## Current limitations

Association lists are unpaginated. Batch writes are not atomic, and loading all three collections together means one failed request prevents the entire refresh from completing. These trade-offs keep the current implementation small but may need reconsideration for larger Trips.

Shared Trips, collaborator permissions, Trip-specific planned destinations and richer itinerary relationships are outside the current association model. Any extension must preserve independent travel records and explicit membership changes.

## Related documentation

- [Trips](trips.md)
- [Countries](countries.md)
- [Cities](cities.md)
- [Flights](flights.md)
- [Domain Model](../architecture/domain-model.md)
- [Database Architecture](../architecture/database.md)
- [API Design](../architecture/api-design.md)
- [Security](../architecture/security.md)
- [ADR-0001: Independent travel records](../decisions/0001-independent-travel-records.md)
- [ADR-0002: Explicit Trip associations](../decisions/0002-explicit-trip-associations.md)
