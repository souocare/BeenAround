# Flights

The Flights feature records journeys by air, whether completed or planned. Users can add flights manually, review their history, view route and timing information, edit or delete records, and link flights to Trips.

A Flight is a personal history record, not a ticket or booking. It exists independently of Trips and geographic visits. Departure, arrival, and transit through an airport never mark its country or city as visited.

## Flight records

Each Flight belongs to one user and refers to shared Airport records for its departure and arrival. Carrier information can reference the Airline catalog or contain a manually entered name.

| Field | Required on creation | Description |
| --- | --- | --- |
| `departureAirportId` | Yes | Departure Airport identifier |
| `arrivalAirportId` | Yes | Arrival Airport identifier, different from departure |
| `departureOn` | Yes | Departure date at the departure airport (`YYYY-MM-DD`) |
| `status` | Yes | `flown` or `planned` |
| `airlineId` | No | Airline catalog reference |
| `airlineName` | No | Manually entered carrier |
| `flightNumber` | No | Flight identifier, normalized on input |
| `departureTime` | No | Departure airport's local clock time |
| `arrivalOn` | No | Arrival airport's local date |
| `arrivalTime` | No | Arrival airport's local clock time; requires an arrival date |
| `aircraftType` | No | Aircraft description |
| `aircraftRegistration` | No | Aircraft registration |
| `seat` | No | Seat |
| `cabinClass` | No | Cabin class |
| `notes` | No | Personal notes |

These are the fields described by the Flutter creation input, using Dart names. API fields use snake_case. Saved records also include an identifier and timestamps. See `backend/app/schemas/flights.py` and `backend/app/models/flight.py` for the authoritative schema.

A Flight's status is explicit. A planned flight does not become `flown` merely because its departure date has passed. An exact departure date is required; partial-year or partial-month flight dates are not supported by the documented creation flow.

## Airport and airline catalogs

Airports and airlines are shared reference data, not user-owned travel events. Their identifiers can be reused across users and flights.

### Airports

The airport picker supports country-based browsing and global search by airport name, code, or associated city. Search requests can be filtered by `country_code` and are paginated. The API requires a search term or country filter; a request without either is not an unrestricted browse operation.

The picker handles loading, empty results, failed requests, and additional pages. Airport metadata includes country context and, where available, coordinates and an IANA timezone identifier. Missing geographic metadata limits derived views but should not invalidate an existing Flight.

Airport search uses the SQLite FTS5 external-content index `airports_fts`, introduced by migration `a40699dd94cf` (following `704360cdf309`). The trigram tokenizer indexes `iata_code`, `icao_code`, `ident`, `name`, and `municipality`, using the airport ID as the row ID. Insert, delete, and indexed-field update triggers synchronize the index. The migration rebuilds the index for existing airports; downgrade removes the triggers and virtual table. Deployment therefore requires SQLite support for FTS5 and its trigram tokenizer.

### Airlines

Users may select an Airline from the catalog, enter its name manually, or leave carrier information unspecified. The airline picker supports paginated browsing and search. When browsing, the client omits `q`; a supplied blank `q` is not equivalent to omitting it.

Entering a flight number can trigger a catalog-based airline suggestion. The form derives carrier-designator candidates from the flight number and debounces detection by 350 ms. It avoids another request when the candidate signature is unchanged and uses a generation counter to discard stale responses. `FlightAirlineDetector` performs the catalog lookup. Unknown or ambiguous results, clearing the flight number, and lookup failures preserve the selected carrier. A manual carrier selection takes precedence over a later suggestion. Failed lookups must not clear the user's choice.

Flight numbers are trimmed, uppercased, and stripped of internal spaces before saving. For example, `TP 1019` becomes `TP1019`. Airline detection does not retrieve flight schedules or verify that a flight operated.

### Catalog updates

The backend includes separate airport and airline import scripts under `backend/scripts/aviation/`. The sources are OurAirports for airports and AviationShop for airlines. Airport imports use `timezonefinder` to resolve timezone identifiers from coordinates when available.

Imports are separate from Alembic schema migrations and must preserve existing flight references. Review import options, licensing, and backup requirements before operating on an installed database.

## Creating a flight

Users can open the common Flight form from Explore or from the Flights section of Trip Details. Both entry points create the same independent Flight record.

The form requires two different airports, an exact departure date, and a status. New forms default to `flown`; the user can explicitly select `planned`. Users can swap the departure and arrival selections. Departure time, arrival date, and arrival time are optional, but arrival time cannot be entered without an arrival date. Clearing the arrival date also clears the arrival time.

Date entry uses the application's adaptive picker. Time entry uses the platform-appropriate picker and 24-hour values. The Additional Details section contains cabin class, aircraft type, aircraft registration, seat, and notes.

`SaveFlightCubit` coordinates submission through `FlightRepository.createFlight`. While saving, the form prevents duplicate submissions. A failed request leaves the form and its inputs available for correction or retry. A successful request closes the form and allows the parent view to refresh. The form validates its fields, rejects identical airports and rejects an arrival time without an arrival date before submission. Both creation and editing use a desktop dialog at widths of at least 800 logical pixels and a mobile bottom sheet otherwise. Outside-tap dismissal and sheet dragging are disabled.

Creating a Flight does not create Visits or associate it with a Trip automatically. When creation begins inside Trip Details, association is offered as a separate step after the Flight has been saved.

## Flight history and details

Explore displays the user's Flights through `FlightsCubit` and `FlightRepository`, using paginated retrieval. Cards combine the personal record with airport and airline display metadata from the catalogs.

Flight Details can be opened from Explore or Trip Details. `openFlightDetails` returns `viewed`, `updated`, or `deleted`; the Explore list refreshes only for the latter two outcomes. The list retains cards when available, exposes pagination failures, and provides an explicit Load More Flights action. It shows the route, status, schedule, carrier, aircraft and seat data, notes, and derived distance or timing when those values can be calculated.

The persisted Flight and backend timing are loaded first. Airport and airline display details are resolved separately. A failed catalog lookup must not discard valid Flight data. Asynchronous responses are guarded against updating a later selection with stale results.

### Route and distance

Flight Details uses MapLibre to show the departure and arrival airports and an approximate great-circle route. The viewport accounts for both endpoints, including routes crossing the antimeridian. If coordinates are missing, the route map may be omitted without preventing access to Flight Details.

The Flutter `flight_distance.dart` utility uses Haversine distance between airport coordinates. Flight Details currently displays rounded kilometres, without applying the distance-unit preference. This is an estimate, not the path actually flown. The backend has its own geographic-distance utility for statistics; exact rounding between both implementations should be checked before claiming identical output.

## Airport-local times and duration

Departure and arrival schedule fields represent local wall-clock times **at their respective airports**. They must not be interpreted using the device timezone.

For Flight Details, `backend/app/services/flight_time.py` uses airport IANA timezone identifiers and Python `zoneinfo` to resolve UTC offsets. The detail response includes a derived `timing` object. The frontend displays this result rather than subtracting local clock values itself. `FlightTimingFormatter` formats elapsed minutes and UTC offsets, including fractional-hour offsets. Ambiguous and nonexistent local times have explanatory tooltips; unresolved offsets display Local time.

| Resolution | Meaning | Consequence |
| --- | --- | --- |
| `valid` | Local time resolves to one instant | UTC offset can be used |
| `ambiguous` | Local time repeats during a daylight-saving transition | Do not choose an instant automatically |
| `nonexistent` | Local time is skipped during a transition | Do not invent an instant |
| `unavailable` | Date, time, or timezone data is missing | Duration remains unavailable |

The service uses timezone fold and round-trip checks for daylight-saving transitions. Elapsed duration requires two valid UTC instants. A `flown` status alone does not provide enough information to calculate it.

## Editing flights

The edit action reuses the Flight form with values from the saved record. Required airport metadata, and a referenced catalog airline where applicable, must be resolved before editing so that missing lookup results do not overwrite stored references. Manual carrier names do not require catalog resolution.

`FlightPatchBuilder` compares the saved Flight with the edited input and sends only changed fields:

| Input in PATCH | Meaning |
| --- | --- |
| Field omitted | Keep the saved value |
| Field set to JSON `null` | Clear a nullable value |
| Field with a changed value | Replace that value |

Required values cannot be cleared. Equivalent time strings such as `19:20` and `19:20:00` do not count as changes. `airlineId` and `airlineName` are compared together as a carrier choice. If the user has changed nothing, no PATCH is sent and `updated_at` remains unchanged.

For example, updating the seat from `12A` to `14A` sends `{"seat": "14A"}`. Clearing it sends `{"seat": null}`.

`PopScope` and an adaptive confirmation dialog protect unsaved changes. Navigation is blocked during an active save. After a successful edit, Details reloads and Explore refreshes when the user returns. The list refresh reloads the first page rather than restoring the full previous pagination window.

## Deleting flights

Flight Details provides a separate Delete action with confirmation. Canceling does not call the API.

`DeleteFlightCubit` handles progress, success, failure, and retry while preventing duplicate requests and navigation during deletion. A failed operation leaves the user on Details with an error; a successful operation closes Details and refreshes the history.

Deleting a Flight removes its Trip association records, but does not delete Trips, CountryVisits, CityVisits, Residences, or Wishlist entries. Unlinking a Flight from one Trip is a different action and leaves the Flight available elsewhere.

## Trips

A Flight can be associated with multiple Trips. A Trip can contain multiple Flights. Links reference existing Flight records rather than copying their data.

From Trip Details, users can add existing Flights using a searchable, paginated picker. Flights already linked to that Trip are excluded. The user selects one or more records and confirms the association.

Users can also create a Flight from Trip Details. After the Flight is saved, the app asks whether to add it to the current Trip:

- **Not now** leaves the new Flight in personal history without a Trip link.
- **Add to Trip** creates the association explicitly.
- If association fails, the Flight remains saved and can be linked later without recreating it.

The UI includes `showAddFlightWithResult(BuildContext)`, which returns the created Flight or `null` on cancel. The earlier `showAddFlight()` boolean result remains in use by Explore.

Trip Details shows associated Flights and lets users open Flight Details or remove an association. Unlinking one Trip does not remove the Flight from others. All association operations must check ownership of the Trip and Flight on the backend.

For the association model and its API, see [Trip Associations](trip-associations.md).

## Map and Statistics

The advanced [Map](map.md) displays airports and routes derived from personal Flight records. Selecting a route or airport is a viewing action and does not change travel history.

[Statistics](statistics.md) includes only `flown` Flights in completed-flight totals and flight-distance metrics. Planned Flights remain excluded, including those with past dates. Flights without usable coordinates still count toward completed flights but contribute no calculated distance. A Flight counts once in global aviation totals even if it appears in several Trips.

Distance is the estimated great-circle distance between airports, not observed flight mileage.

## Implementation reference

### Backend

| Area | Modules |
| --- | --- |
| API | `app/api/flights.py`, `airports.py`, `airlines.py`, `trip_associations.py` |
| Schemas | `app/schemas/flights.py`, `airports.py`, `airlines.py`, `trip_associations.py` |
| Models | `app/models/flight.py`, `airport.py`, `airline.py`, `trip_flight.py` |
| Repositories | `app/repositories/flights.py`, `airports.py`, `airlines.py`, `trip_associations.py` |
| Services | `app/services/flights.py`, `flight_time.py`, `airport_timezones.py` |
| Domain | `app/domain/flights.py`, `geographic_distance.py` |
| Imports | `scripts/aviation/import_airports.py`, `import_airlines.py` |

Routers expose the API, while domain, service, and persistence modules handle the corresponding operations. Exact ownership checks and transaction boundaries should follow the implementations in those modules.

### API

Flight and catalog operations:

| Action | Request | Notes |
| --- | --- | --- |
| List | `GET /api/v1/flights` | Paginated; frontend uses `limit`, `offset`, and `status` |
| Create | `POST /api/v1/flights` | Independent Flight |
| Details | `GET /api/v1/flights/{flight_id}` | Includes derived `timing` |
| Edit | `PATCH /api/v1/flights/{flight_id}` | Omitted fields differ from explicit `null` |
| Delete | `DELETE /api/v1/flights/{flight_id}` | Removes the record after authorization |
| Airports | `GET /api/v1/airports` | Search or `country_code` filter; paginated |
| Airlines | `GET /api/v1/airlines` | Query search or browse when `q` is omitted |
| Airport details | `GET /api/v1/airports/{airport_id}` | Catalog metadata |
| Airline details | `GET /api/v1/airlines/{airline_id}` | Catalog metadata |

Trip association routes are defined in `app/api/trip_associations.py`. This page does not duplicate their request and response contracts; see [API Design](../architecture/api-design.md) and [Trip Associations](trip-associations.md).

An illustrative creation payload is:

```json
{
  "departure_airport_id": 1,
  "arrival_airport_id": 2,
  "departure_on": "2026-11-01",
  "status": "flown",
  "flight_number": "TP1019",
  "departure_time": "19:20",
  "arrival_on": "2026-11-01",
  "arrival_time": "22:15"
}
```

The example demonstrates field names and date formats; endpoint schemas remain the source of truth for complete validation and response shapes.

### Flutter

The feature is organized under `frontend/lib/features/flights/`:

| Area | Components |
| --- | --- |
| Domain | `flight.dart`, `flight_input.dart`, `flight_repository.dart`, `flight_patch_builder.dart` |
| Domain utilities | `flight_number.dart`, `flight_distance.dart`, `flight_route_geometry.dart` |
| Data | Flight, Airport, and Airline repository adapters |
| Application | `flights_cubit.dart`, `save_flight_cubit.dart`, `delete_flight_cubit.dart`, `flight_details_cubit.dart`, `flight_airline_detector.dart` |
| Presentation | `add_flight_form.dart`, `airport_picker.dart`, `airline_picker.dart`, `flight_card.dart`, `flight_details_page.dart`, `flight_route_map.dart`, `adaptive_flight_time_picker.dart` |
| Navigation | `open_flight_details.dart` |

See [Frontend Architecture](../architecture/frontend.md) for shared state management and networking conventions.

## Error handling and tests

A failed catalog lookup is distinct from a failed personal Flight request. Inputs remain available after save errors, and stale search or airline detection results cannot overwrite newer state. Destructive actions require confirmation. Flight records must remain private to their owner, including reads, edits, deletion, and Trip associations.

Regression tests should cover:

1. Airport and airline search, browse, pagination, and blank-query behavior.
2. Required fields, same-airport rejection, arrival date/time dependencies, and flight-number normalization.
3. User-selected carrier overriding delayed detection; failed lookups preserving input.
4. Creation failures and retries without duplicate submissions.
5. Local-time interpretation, DST ambiguity, nonexistent times, UTC offsets, and missing timezone data.
6. Route maps and distance calculations, including missing coordinates and antimeridian crossings.
7. Minimal PATCH behavior, explicit `null`, no-op edits, and manual/catalog carrier switching.
8. Unsaved-edit confirmation, delete confirmation, navigation guards, and list refresh.
9. Trip multi-selection, multi-Trip membership, unlinking, and post-create association failure recovery.
10. Cross-user access denial and no inferred Visits from Flight routes.
11. Statistics excluding `planned`, deduplicating Flights across Trips, and handling absent coordinates.

The test suites include backend API, timing, and catalog tests and Flutter Flight feature tests. Test coverage and pass status should be evaluated against the current branch when changes are made.

## Current scope and follow-up work

The feature supports manual Flight records; it does not offer live flight tracking, automatic schedule imports, booking functions, or verified flown trajectories. Duration and route estimates depend on the available airport and schedule data.

Future work may include flight-data provider integrations and improved list pagination restoration. Such additions need separate API, privacy, and error-handling decisions.

Draw.io sources and SVG exports for flight registration, editing, deletion, timing, and entity relationships are planned but have not been created. See [Diagrams](../diagrams/README.md).

## Related documentation

- [Domain Model](../architecture/domain-model.md)
- [Database](../architecture/database.md)
- [Backend Architecture](../architecture/backend.md)
- [API Design](../architecture/api-design.md)
- [Security](../architecture/security.md)
- [Explore](explore.md)
- [Trips](trips.md)
- [Trip Associations](trip-associations.md)
- [Map](map.md)
- [Statistics](statistics.md)
