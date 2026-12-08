# Cities and City Visits

Cities are shared geographic catalog entries. City visits are personal records of travel to those destinations. A user can visit the same city repeatedly, live there, or add it to a wishlist without those actions implying one another.

A city visit does not automatically create a country visit or mark a country as visited. Country visits and Trips are optional, explicit relationships, not prerequisites for recording a city visit.

## City catalog

The catalog is derived from GeoNames. Each city has an integer identifier, name, optional ASCII name, country code, coordinates, optional population and feature code. Country names are obtained from the country catalog. Names are not unique identifiers; cities with identical names can coexist.

The catalog is shared and read-only through the application. Personal records reference existing cities rather than creating geographic entries from arbitrary text. See [Geography Data](../GEOGRAPHY_DATA.md) for dataset provenance and preparation.

### Native and Web access

`CityRepository` defines search, country city counts and ID resolution. The platform factory selects `LocalCityRepository` on native platforms and `ApiCityRepository` on Web. Native catalog queries use the bundled SQLite database; Web queries use the authenticated server API. Personal city visits use the server API on both platforms.

`LazyCityRepository` initializes its underlying handle on first use, shares concurrent initialization requests, and permits another initialization attempt after failure. Closing the repository prevents further operations and releases the native database handle, including when initialization finishes after closure. The Web handle does not own the API client.

Native and server catalogs must maintain compatible city identifiers. Local catalog availability does not imply offline support for personal visit writes.

### Search contract

Search accepts a text query, a country code, or both. Text is trimmed and country codes are trimmed and uppercased. The query matches the city name or ASCII name; SQL wildcard characters are escaped and treated literally.

When text is supplied, results are ranked by exact match, prefix match and then substring match. Within each relevance group, the selected ordering applies:

| Sort | Ordering |
| --- | --- |
| `population` (default) | Population descending, unknown population last, then lowercase name, original name and ID. |
| `name` | Lowercase name, original name and ID. |

Country-only searches use the selected ordering without relevance ranking. Search returns `items`, `total`, `limit` and `offset`. The default limit is 20, accepted limits are 1–100, and offsets must be nonnegative. The server additionally constrains query length to 200 characters and country code length to two characters. An unknown country returns no matching cities.

Country city counts include catalog countries with zero cities. These counts describe the catalog, not the user's travel history.

### ID resolution

Resolution retrieves cities by positive integer IDs. A request accepts at most 200 IDs before deduplication, preserves the first occurrence of each ID and omits unknown IDs. Empty input returns an empty result; the Flutter repositories avoid a network or database query in that case.

The native implementation uses a parameterized SQLite query and restores the requested ordering. The Web implementation calls `POST /api/v1/cities/resolve`. Consumers resolving larger sets must split them into batches. This operation does not modify the catalog or personal records.

## City browser

`CityBrowser` is the catalog picker used by destination registration. It initially loads country city counts and sorts countries by case-insensitive name, then country code. Users can browse a country's cities or search globally and select a city with its country context.

Global city search uses population ordering. Country browsing supports population and alphabetical ordering. Both load 30 cities per page, with explicit load-more controls. Text changes are debounced by 300 milliseconds. Changing a query or country sort resets the relevant result list and pagination.

Request generations and mounted checks prevent outdated city-search responses from replacing current results. Pagination guards prevent concurrent load-more requests, retain loaded items on failure and stop after an unexpected empty page. Initial failures and pagination failures have separate retry paths.

Opening a country preserves the global query and loaded results. Returning to the country list restarts an interrupted global search when necessary. Selecting a catalog city only returns the selected identity; it does not persist a visit.

## Personal visit records

Each `CityVisit` has a UUID identity, portable identity for personal data transfer, owner, catalog city, start and end dates with independent precisions, optional `country_visit_id`, and timestamps.

Multiple records for the same user and city are allowed. The catalog city and user must exist. Deleting a user removes their visits; deleting a referenced catalog city is restricted. Deleting a country visit clears the optional link through `ON DELETE SET NULL`, preserving the city visit.

The repository lists only the authenticated user's visits, joining city and country names for display. Results are ordered by creation timestamp descending and ID descending. Lookup and deletion are scoped to both visit ID and owner.

### Dates

Both date boundaries are required. Each supports `day`, `month` or `year` precision, and the two precisions may differ. Partial dates use canonical stored dates with precision metadata. Validation considers the possible interval represented by a partial date rather than treating every boundary as an exact day.

Omitted precision on creation defaults to day where supported by the schema. PATCH preserves omitted fields; supplying a date without its precision defaults that boundary to day. Precision-only updates are supported subject to validation, including restrictions on increasing precision without supplying a date. Required dates cannot be cleared.

The backend validates the resulting complete range. Flutter uses shared date validators and `VisitDateSerializer` for immediate feedback and consistent request fields. Nullable date handling in presentation models is defensive compatibility behavior, not permission to create undated visits.

## API

All routes below require authentication. Web POST, PATCH and DELETE requests are subject to the application's CSRF rules.

| Method | Path (relative to `/api/v1`) | Success | Purpose |
| --- | --- | --- | --- |
| GET | `/cities` | 200 | Paginated catalog search. |
| GET | `/cities/countries` | 200 | Catalog city counts by country. |
| POST | `/cities/resolve` | 200 | Resolve catalog IDs without writing records. |
| GET | `/cities/{city_id}/trips` | 200 | Associated Trips for the current user. |
| GET | `/city-visits` | 200 | List personal city visits. |
| POST | `/city-visits` | 201 | Create a city visit. |
| PATCH | `/city-visits/{visit_id}` | 200 | Update an owned city visit. |
| DELETE | `/city-visits/{visit_id}` | 204 | Delete an owned city visit. |

Creation accepts `city_id`, date fields and optional country association inputs. The response includes the visit's city and country display information and nullable `country_visit_id`. PATCH supports city identity, date fields and the country association; the current edit sheet does not expose changing the city itself.

Missing or non-owned visits and unavailable association targets return 404. Invalid inputs and incompatible geographical relationships are rejected with 422. A country date expansion conflict uses 409. See [API Design](../architecture/api-design.md) for shared contracts.

## Country visit associations

A city visit may reference one country visit; a country visit may reference multiple city visits through their foreign keys. Both must belong to the same user and the city must belong to the country represented by the country visit.

Creation offers three choices:

- Not associated: save only the city visit.
- Link an existing country visit: explicitly select an owned visit to the matching country.
- Create a new country visit: explicitly submit its dates in `new_country_visit` together with the city visit.

`country_visit_id` and `new_country_visit` are mutually exclusive. Joint creation is atomic: a failed city creation must not leave a newly created country visit behind.

PATCH can retain the association by omitting `country_visit_id`, replace it with an existing compatible visit ID, or remove it by supplying `null`. Creating a new country visit is not part of the PATCH contract.

### Date expansion

An associated city visit must fit within the country visit's precision-aware date coverage. When it does not fit, the server can propose expanding the country visit rather than silently changing its dates.

1. The client submits the intended city creation or update.
2. The server returns a 409 conflict with `COUNTRY_VISIT_DATE_EXPANSION_REQUIRED` and the proposed expansion. No expansion is applied at this stage.
3. The user reviews the proposed change and explicitly accepts or declines it.
4. On acceptance, the client repeats the original request with `country_date_expansion` containing the approved confirmation.
5. The backend checks that the proposal still matches the current country visit and the required expansion. A valid confirmation applies the country and city changes atomically; stale, altered or unnecessary confirmations are rejected.

Expansion may extend either or both country boundaries and must account for partial-date precision. The backend remains authoritative even when the client has already validated the selection.

`ApiCityVisitsRepository` maps a well-formed expansion-required response to `CountryVisitDateExpansionRequired`. Malformed proposal payloads fall back to ordinary API error handling.

`AddCityVisitCubit` retains the original city, dates, precisions, selected country visit and proposal in `PendingCityVisitCreation`. `EditCityVisitCubit` retains the visit ID and an unmodifiable snapshot of the submitted changes in `PendingCityVisitUpdate`. Both require the original proposal object and matching request values before resubmission. Dismissing the proposal returns the Cubit to its idle state without confirming a write.

Country visit edits must also respect their linked city visits. See [Countries](countries.md) for the reverse relationship and deletion behavior.

## Registration and Trip integration

The Add Destination workflow records an explicit city visit after catalog selection and date entry. The user may select or create a Trip, or leave the visit independent. Compatible Trips can also be suggested after registration; suggestions never create associations automatically.

`AddCityVisitCubit` validates city identity and dates, prevents duplicate submissions while busy or after successful creation, and submits through `CityVisitsRepository`. When a Trip is selected, it saves the visit first and then calls `TripAssociationRepository.addCityVisit`.

A failed Trip association does not undo the saved visit. The Cubit retains the created visit ID and selected Trip ID, exposes an association-failure state and allows retrying only the association. The user can finish without the Trip rather than creating another visit.

The standard registration flow refreshes affected Explore sources and can offer removal of an existing wishlist entry. See [Explore](explore.md) and [Trip Associations](trip-associations.md) for the surrounding workflows.

## City details and visit management

`VisitedCitiesCubit` loads personal visits, retains the previous list during loading and failure, and ignores outdated responses using request generations. Its ready state contains an unmodifiable list. `VisitedCitiesState` groups visits by city ID, not name, and sorts grouped cities by lowercase name, country code and ID. Total visits and distinct visited cities are separate counts.

`CityDetailsPage` supports both a legacy `VisitedCity` input and `fromCatalog`, which can open a destination without visits. Catalog-based details also observe residence and wishlist state. They show the city identity, explicit visit count or Not visited, Lived controls when applicable, and wishlist note/removal controls.

The page has Overview, Visits and Trips tabs. Overview shows statistics and up to three recent visits; View all opens the complete history. Visit history sorts by start date descending, falling back to end date and then creation time. Undated compatibility records appear after dated records. Last visited uses the latest recorded end date, falling back to start date.

A page-scoped `CityTripsCubit` loads associated Trips independently. The Trip count is displayed only when that request is ready; otherwise it is shown as unavailable. Trip failures have a retry path. Pull-to-refresh reloads visits and Trips concurrently, and returning from Trip Details refreshes the Trip list.

### Editing

The edit sheet initializes from the selected visit, including its precision and country association. It loads existing country visits when needed and filters candidates to the matching country. A changed association must be a valid loaded candidate or an explicit removal.

The sheet submits only changed date boundaries, their precisions and association fields. No changes closes the sheet without a write. During submission or pending expansion, association interaction is blocked. If confirmation produces another expansion-required response, the sheet dismisses that proposal and asks the user to review and save again.

Successful editing reloads personal city visits.

### Deletion

Deletion requires confirmation of the individual visit. After success, the page reloads personal city visits. Legacy visit-only details return to the previous page when a successful reload shows no remaining visits. Catalog-based details remain open even after the last visit is removed.

Deleting a city visit removes its Trip association rows, not the Trips themselves. It does not delete the city catalog entry, associated country visit, residence or wishlist entry.

## Explore integration

Explore combines explicit visits, city residences and city wishlist entries into one destination summary per city ID. It resolves distinct catalog identities in batches and derives Been, Lived, Wish and Multiple Visits independently. A residence-only or wishlist-only destination is not counted as visited.

The aggregated list is a presentation model, not a persisted travel record. See [Explore](explore.md), [Residences](residences.md) and [Wishlist](wishlist.md).

## Implementation map

| Responsibility | Location |
| --- | --- |
| Catalog routes and persistence | `backend/app/api/cities.py`, `backend/app/repositories/cities.py`, `backend/app/models/city.py` |
| Visit routes, schemas and persistence | `backend/app/api/city_visits.py`, `backend/app/schemas/city_visits.py`, `backend/app/repositories/city_visits.py`, `backend/app/models/city_visit.py` |
| Country association rules | `backend/app/domain/city_country_visit_association.py` |
| Joint creation | `backend/app/services/city_country_visit_creation.py` |
| Catalog and visit repositories | `frontend/lib/features/geography/` |
| Registration, details and visit management | `frontend/lib/features/explore/` |
| Shared date serialization | `frontend/lib/core/models/` |
| Trip relationships | `frontend/lib/features/trips/` |

## Regression coverage

Backend tests in `test_cities_api.py`, `test_city_visits_api.py`, `test_city_country_visit_association.py`, `test_city_model.py` and `test_city_visit_model.py` cover catalog search, ranking, pagination, ID resolution, authentication, ownership, required dates, repeated visits, association compatibility, joint creation and confirmed expansion rollback.

Flutter repository tests cover local and remote search, ID resolution, error mapping and lazy initialization. Explore tests cover browser navigation and pagination, stale responses, creation and editing validation, exact expansion confirmation, association retry without duplicate creation, details history, deletion and associated Trip loading.

Important regression boundaries are cross-user access, catalog identity consistency, independent travel statuses, atomic country/city writes and preservation of records when associations are removed.

## Current limitations

- Native and Web search have similar ranking and pagination contracts, but parameter-length validation and Unicode case matching are not guaranteed identical.
- City Details reloads only city visits after editing or deletion. A country date expansion can therefore leave other country summaries stale, and deletion of a linked visit can leave the displayed associated Trip list stale until refreshed.
- City Details derives visit status from the retained visit list without an explicit readiness check. An initially empty list during loading or failure can appear as Not visited.
- Returning from country browsing during an interrupted global load-more request may leave the global pagination busy flag set. This interaction needs regression verification.

These limitations do not change the underlying ownership or association rules.
