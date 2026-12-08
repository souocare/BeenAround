# Explore

Explore is the main destination for browsing and maintaining personal travel history. It combines countries, cities and flights with residence and wishlist information. Trips organize independent records, while Map provides a more detailed geographic view.

## 1. Travel history and destination status

Explore derives its destination summaries from shared geographic catalogs and user-owned records. There is no separate persisted destination-status entity.

| Status | Country | City |
|---|---|---|
| Been | At least one explicit country visit | At least one explicit city visit |
| Lived | A residence in the country, including a city residence | A residence identifying that city |
| Wish | An explicit country wishlist entry | An explicit city wishlist entry |
| Multiple Visits | At least two explicit country visits | At least two explicit city visits |

Statuses are independent and can overlap. A residence does not create a visit. A city visit does not imply a country visit, and a city wishlist entry does not imply a country wishlist entry. Country-only residences and wishlist entries do not imply city-level statuses. Flights and airport transit do not establish Been status.

Deleting the last visit removes Been status but leaves any independent residence or wishlist entry intact. A destination disappears from personal history only when it has no remaining applicable status.

Visit dates retain their recorded year, month or day precision. Presentation must not imply a more precise date than the user supplied.

## 2. Explore screen

`ExplorePage` is opened by the authenticated application shell. Its overview contains a world map, compact country statistics, an add-record action and three history tabs: Countries, Cities and Flights. Countries is the initial tab.

`WorldOverviewMap` receives the distinct country codes from explicit country visits. The two compact statistics are Countries visited (distinct codes) and Total visits (number of country visit records). Neither includes city visits, residences, wishlist entries or flights.

The overview currently uses raw country visit counts. The account's country-counting standard and continent overrides are not applied by Explore. See [Preferences](preferences.md) for the distinction between persisted preferences and their integration into individual features.

On narrow layouts, a floating add button becomes available as the header action scrolls out of view. Country search uses a Cupertino search field on native iOS and a Material text field elsewhere.

### Countries

The country list combines catalog identity and flag, visit summaries and travel statuses. Countries with only Lived or Wish status are included. Country Details provides access to the underlying visits and related travel information rather than editing the aggregate itself.

### Cities

The city list includes referenced catalog cities with any applicable status, even when they have no visits. City Details supports both a visit-backed entry path and `CityDetailsPage.fromCatalog(...)`. The latter allows access to residence-only and wishlist-only destinations. When the final visit is removed, the visit-backed path can return to Explore, while catalog-backed details can continue to represent remaining statuses.

The personal city list is distinct from `CityBrowser`, which is used for catalog selection and supports country browsing, global search, pagination and population or name ordering.

### Flights

Flights are independent personal records displayed through the Flights tab. `FlightsCubit` uses `FlightCatalogResolver` with airport and airline repositories to resolve reference information. The initial flight load is deferred until the Flights tab is selected, unless an earlier operation has already loaded its state.

See [Flights](flights.md) for registration, editing and flight-specific presentation.

## 3. Search, filters and sorting

Country and city history use the same filter and sort enums, with separate presentation state. The default filter is All and the default order is Name A–Z.

| Filter | Result |
|---|---|
| All | Any destination with Been, Lived or Wish status |
| Been | Explicit visits |
| Lived | Qualifying residences |
| Wish | Explicit wishlist membership |
| Multiple Visits | Two or more explicit visits |

Search is trimmed, case-insensitive substring matching, applied together with the selected filter.

| History | Searchable fields | Ordering tie-breakers |
|---|---|---|
| Countries | Name, alpha-2 code, alpha-3 code | Country code |
| Cities | Name, ASCII name when available, country name, country code | Country code, city ID |

Name A–Z and Name Z–A compare names case-insensitively. Most visited orders by descending explicit visit count, then ascending name and the same tie-breakers. Descending name order does not reverse the tie-breakers.

`filterExploreCountries` and `filterExploreCities` are pure functions returning unmodifiable lists. They exclude destinations without travel status and do not modify their inputs or access repositories.

These controls search personal history, not the entire city catalog. Catalog lookup has its own search and pagination behavior.

## 4. Recording travel

`showAddRecord` opens a selector for Country, City or Flight. At widths of at least 800 logical pixels it uses a dialog; on narrower layouts it uses a modal bottom sheet. Country and City open `showAddDestination` with the corresponding initial destination type. Flight opens its dedicated registration flow.

Although the selector describes country and city registration in terms of visits, the standard destination form supports Been, Lived and Wish. Each status uses its own persistence workflow.

| Choice | Operation |
|---|---|
| Been | Create an explicit country or city visit |
| Lived | Save a residence, including overlap confirmation when required |
| Wish | Add an explicit wishlist entry |
| Flight | Save a flight independently of geographic visits |

The standard destination form uses a dialog on desktop and a scroll-controlled bottom sheet on narrow layouts. The form disables passive dismissal through the dialog barrier or sheet drag. Feature-specific validation and confirmation rules remain in the corresponding workflows.

City visit registration supports no country-visit association, linking an existing country visit or explicitly creating a new country visit. Date expansion requires its own confirmation when applicable. This relationship is distinct from linking a visit to a Trip.

### Trip associations

Visits can be created without Trips. Compatible Trip suggestions are advisory; association requires explicit selection and confirmation. Partial dates may affect compatibility. See [Trips](trips.md) and [Trip Associations](trip-associations.md).

Visit persistence and subsequent Trip association are separate operations. If a link fails after a successful visit save, the form offers Retry Association or Finish Without Trip. Retrying the link must not create another visit.

The standard flow can show inline suggestions. If no Trip was selected and suggestions were not already shown, the post-registration flow may load the persisted visit, require both date boundaries, fetch Trips and evaluate compatibility using the persisted dates rather than the original form values.

### Wishlist follow-up

After recording a visit or residence, the standard flow refreshes wishlist state before checking for an entry matching the recorded destination. If an entry exists, the user may remove it or keep it. A city registration checks the city entry; a country registration checks the country entry.

`runPostRegistrationFollowUps` runs the wishlist action first and optional Trip suggestions afterwards. Each is independently protected against failure. Once registration has succeeded, failure in either follow-up does not change the successful registration result. A failed initial registration runs neither action.

### Contextual creation from Trips

`showAddDestinationWithResult` opens the form in `AddDestinationMode.tripPicker`. It returns a `CreatedVisitResult` containing the persisted visit ID and whether it is a country visit.

This mode creates a temporary `ExploreCubit` to load catalog data independently of Explore navigation. The temporary Cubit is closed in a `finally` block. The form does not require the standard residence, wishlist or Trip association repositories and does not run wishlist follow-ups or Trip suggestions. The picker remains responsible for confirming the association. Creating a visit does not itself link it to the Trip.

## 5. State and ownership

The feature is located under `frontend/lib/features/explore/`. It composes existing repositories and Cubits rather than introducing a backend Explore aggregate.

| Component | Responsibility and scope |
|---|---|
| `ExploreCubit` / `ExploreState` | Session-scoped country catalog, country visits and explicit visit counts |
| `VisitedCitiesCubit` | Page-scoped city visit records |
| `ResidencesCubit` | Page-scoped residence records |
| `WishlistCubit` | Page-scoped wishlist records |
| `ExploreCitiesCubit` | Page-scoped catalog resolution and city aggregation |
| `FlightsCubit` | Page-scoped flight history and aviation reference resolution |
| `CountryTripsCubit`, `CityTripsCubit` | Destination-specific Trip information |

The authentication gateway provides the shared `ExploreCubit`. `ExplorePage` provides the other history Cubits through `MultiBlocProvider`; the visit, residence and wishlist providers load their respective records when created. Flights are loaded on demand.

Nested routes receive existing shared Cubits through `BlocProvider.value` and repositories through the appropriate repository providers. These routes must not close borrowed instances. Contextual Trip-picker creation is an exception with explicit ownership of its temporary Cubit.

### Country aggregation

`ExploreCubit.load()` fetches the country catalog followed by country visits. It publishes the new lists together only after both requests succeed. Loading and failure states retain the previous lists. A request generation prevents older responses from replacing newer data; closing the Cubit invalidates pending requests.

`aggregateExploreCountries` counts explicit visits, direct country residences and city residences separately and collects explicit country wishlist codes. It returns an entry for each catalog country, including those without status. Filtering removes entries without status from personal history.

The country presentation maintains a `_CountryTravelSnapshot` containing aggregated entries and visit summaries. It replaces this snapshot only when country, residence and wishlist sources are all ready. An empty complete snapshot is valid. During refresh or failure, the last complete snapshot remains available.

### City aggregation

`collectExploreCityIds` collects distinct IDs from city visits, city residences and city wishlist entries. `ExploreCitiesCubit` resolves these through `CityRepository` in batches of at most 200 IDs. Catalog access is platform-dependent; see [Frontend Architecture](../architecture/frontend.md).

`aggregateExploreCities` combines resolved metadata with visit counts, residence counts and wishlist membership. It includes only referenced cities, deduplicates resolved metadata by ID and returns an unmodifiable list ordered by name, country code and ID. Missing metadata for any referenced city raises an error rather than silently dropping a destination.

`_synchronizeExploreCities` listens to the three source Cubits and runs an initial post-frame synchronization. All three sources must be ready before a fresh aggregate is produced. Identical source-state instances do not trigger repeated resolution. When a source becomes incomplete, the remembered source references are cleared and the aggregate is invalidated as necessary.

`ExploreCitiesCubit` retains existing entries in initial, loading and failure states. Request-generation checks before and after catalog calls and before publishing prevent stale asynchronous results from replacing newer state. Resolution failures produce the message `Unable to load Explore cities.`

### Refresh after changes

A successful country or city registration refreshes country visits/catalog, city visits, residences and wishlist concurrently. City aggregation follows the resulting source-state changes. A successful flight registration refreshes only `FlightsCubit` through this entry point. Cancelled or unsuccessful registration does not trigger the same refresh.

Personal data import from Profile refreshes the session-scoped `ExploreCubit`, preferences and Profile statistics when data may have changed. This is guarded by the authenticated user ID, session generation, mounted context and Cubit lifecycle. Page-scoped Explore sources are loaded through their own providers when Explore is opened; the import callback does not directly refresh every Explore Cubit.

## 6. Loading, errors and empty history

The screen distinguishes an initial load from an existing history being refreshed.

| Situation | Behavior |
|---|---|
| Initial country load without retained records | Full loading state |
| Initial country failure without retained records | Error state with retry |
| Country sources refreshing with a complete snapshot | Retained country results and linear progress indicator |
| Country visit refresh failure | Error indication with retry of country data |
| Residence or wishlist failure | Retry of the failed sources; retain a complete snapshot if available |
| Complete country history without destinations | No destinations yet |
| Existing country history with no filter matches | No matching countries |
| City source or resolution failure | Error feedback rather than a definitive empty result |

City history distinguishes source failures from aggregate loading and failure state. Its presentation uses retained entries to distinguish initial loading from refresh and suppresses definitive empty messages while loading or failing. The country snapshot is explicitly nullable, whereas city state retains a list; an empty retained city list should not be assumed to provide identical snapshot semantics.

The map and compact statistics read `ExploreState` directly, rather than the combined country-status snapshot. The independent source requests do not constitute a single transactional server snapshot.

## 7. Backend integration and privacy

Explore uses existing authenticated REST endpoints under `/api/v1`.

| Resource | Purpose |
|---|---|
| `/countries`, `/cities` | Shared geographic catalogs |
| `/cities/resolve` | Resolve referenced city IDs on the API-backed catalog path |
| `/country-visits`, `/city-visits` | Personal visit history |
| `/residences`, `/wishlist` | Personal destination statuses |
| `/flights`, `/airports`, `/airlines` | Flight history and aviation reference data |
| `/trips` and Trip association routes | Explicit organization of existing records |

See [API Design](../architecture/api-design.md) for methods, payloads and error contracts. The backend remains authoritative for validation, ownership and persistence. Client aggregation and filtering are not authorization controls.

Travel summaries belong to the authenticated session. Switching users or servers must not reuse personal state from another session. See [Authentication](authentication.md) and [Security](../architecture/security.md).

## 8. Regression coverage

The existing Flutter test suite includes Explore-specific files covering the following areas:

| Area | Test files |
|---|---|
| Country loading and summaries | `explore_cubit_test.dart`, `country_visit_summary_test.dart` |
| Aggregation and filters | `explore_country_aggregation_test.dart`, `explore_city_aggregation_test.dart`, `explore_countries_filter_test.dart`, `explore_cities_filter_test.dart` |
| City resolution and state | `explore_cities_cubit_test.dart`, `explore_cities_state_test.dart`, `visited_cities_cubit_test.dart` |
| Presentation | `explore_page_test.dart`, `city_details_page_test.dart`, `country_details_page_test.dart`, `city_browser_test.dart` |
| Registration and follow-ups | `add_destination_sheet_test.dart`, `add_country_visit_cubit_test.dart`, `add_city_visit_cubit_test.dart`, `post_registration_follow_ups_test.dart` |
| Editing and deletion | Visit edit/delete Cubit and widget tests |
| Trip information | `country_trips_cubit_test.dart`, `city_trips_cubit_test.dart` |

Important regression requirements include overlapping statuses, deterministic sorting, missing city metadata, stale responses, refresh failures, empty versus filtered history, independent visit creation, explicit Trip linking, and optional follow-up failures. Tests should also protect provider ownership, session isolation and partial-date presentation. File presence alone does not establish that every requirement has a dedicated passing test.

## 9. Related documentation

- [Countries](countries.md), [Cities](cities.md), [Residences](residences.md), [Wishlist](wishlist.md)
- [Flights](flights.md), [Trips](trips.md), [Trip Associations](trip-associations.md)
- [Map](map.md), [Statistics](statistics.md), [Preferences](preferences.md)
- [Personal Data Import](personal-data-import.md)
- [Domain Model](../architecture/domain-model.md), [Frontend Architecture](../architecture/frontend.md), [API Design](../architecture/api-design.md)
- [Architecture diagrams](../diagrams/README.md)
