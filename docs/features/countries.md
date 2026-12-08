# Countries and country visits

Countries records where a user has travelled. Each visit is an independent historical record, even when several visits refer to the same country. Explore, Map, Trips and Statistics use these records without owning them.

## Country catalog and destination status

The shared catalog contains 249 ISO 3166-1 countries and territories. Its size is not a count of sovereign states. Each country has four fields:

| Field | Meaning |
| --- | --- |
| `code` | ISO alpha-2 primary key |
| `alpha3_code` | Unique ISO alpha-3 code |
| `name` | Country name |
| `continent` | Default continent assignment |

The versioned catalog is stored in `backend/app/data/countries.json`. Alembic seeds the catalog; subsequent changes must preserve references from personal records. Country geometry is maintained separately from catalog identity. See [Geography Data](../GEOGRAPHY_DATA.md).

Destination statuses describe independent records:

| Status | Source |
| --- | --- |
| Been | At least one explicit country visit |
| Lived | A residence in the country or one of its cities |
| Wish | An explicit country wishlist entry |

These statuses can coexist. City visits, flights, airport transit and residences do not automatically create country visits. A city wishlist entry does not automatically add its country to the wishlist.

Country counting preferences and personal continent overrides do not change catalog identifiers or create travel records. Their integration into Explore and Statistics is separate from the preference storage implemented today. See [Preferences](preferences.md).

## Country visits

`CountryVisit` belongs to one user and references one catalog country. Multiple visits to the same country, including overlapping periods, are allowed.

The model contains an internal UUID, owner UUID, country code, start and end dates, independent date precisions, creation and modification timestamps, and a portable UUID. Portable identity is unique within the owner's country visits and supports matching records during personal data import. It is not exposed by the ordinary country-visit response.

The database requires both dates and both precisions. It enforces canonical date precision and valid date ranges, indexes `(user_id, country_code)`, restricts deletion of referenced catalog countries and cascades deletion of the owning user.

See [Database](../architecture/database.md) and [Personal Data Export](personal-data-export.md).

## Visit dates

A visit requires a start and end boundary. Each can have a different precision.

| Precision | User knowledge | Canonical storage |
| --- | --- | --- |
| `day` | Exact calendar date | Actual date |
| `month` | Month and year | First day of the month |
| `year` | Year | January 1 |

Canonical dates are not necessarily actual travel days. Validation compares the earliest possible start with the latest possible end. For example, a start known only as June 2025 and an exact end of 10 June 2025 can describe a valid visit.

The backend centralizes date interpretation in `app/domain/visit_dates.py` and database constraints in `app/domain/visit_date_constraints.py`. Flutter uses `CountryVisitDateValidator`, `VisitDateChangesValidator` and shared date serialization models.

Creation requires both dates. Omitted precision defaults to `day`; explicit null precision is not a substitute for omission. Updates preserve omitted fields, reject clearing required boundaries and validate the resulting range. Changing a date without supplying its precision defaults that boundary to day precision. Precision-only updates are supported subject to domain validation; increasing precision without providing the necessary date is rejected.

The response schema and Flutter read model still permit nullable dates and precisions for compatibility. This does not make undated visits valid under the current write contract.

## Explore

Explore combines the country catalog with personal visits, residences and wishlist entries. Its country list supports search, destination-status filters and sorting by name or visit count. Multiple Visits matches countries with more than one explicit visit.

A country with several visits contributes once to the unique visited-country count and once per record to the total visit count. `summarizeCountryVisits` derives the count and latest stored end date, falling back to the start date for older incomplete records.

Explore retains its last complete country aggregate during source refreshes. See [Explore](explore.md) for browsing, aggregation and refresh behavior.

## Country Details

Country Details opens for a selected catalog country, including destinations without an explicit visit. The header, country map and summary reflect its current visit status. Residence controls and wishlist note/removal actions appear when corresponding records exist.

The summary displays visit count, distinct visited-city count, associated Trip count and last-visited information. The Trip count is shown as a dash until the Trip state is ready.

| Tab | Content |
| --- | --- |
| Overview | Up to three recent visits, with View All Visits when more exist |
| Visits | Complete visit history with edit and delete actions |
| Cities | Visited cities in the country, with navigation to City Details |
| Trips | Explicitly associated Trips, with retry on loading failure and navigation to Trip Details |

Visits are sorted by stored start date descending, falling back to end date and then creation time. The latest stored end date (or start fallback) drives the last-visited summary. These comparisons use stored calendar values rather than uncertainty intervals.

The floating add button opens destination registration with the country preselected. Successful registration and pull-to-refresh reload country data, visited cities, residences, wishlist and associated Trips. Returning from Trip Details refreshes the Trip list. Editing or deleting a visit refreshes Explore's country data; wishlist mutations refresh the wishlist source.

Deleting the last visit keeps Country Details open. A country can remain relevant through residences, wishlist entries or city history.

## Registering and managing visits

### Create

Select a country, enter both date boundaries and their precision, then save. A visit can be created without a Trip. The registration workflow can offer optional Trip suggestions and wishlist follow-ups after saving; these do not determine whether the visit exists.

`AddCountryVisitCubit` validates the country selection and dates before calling the repository. It defaults missing precision to day, rejects an empty selected Trip identifier and prevents another submission while busy, after success or after a known successful creation.

When an explicit Trip is supplied to the Cubit, creation and association are separate requests. If association fails, the Cubit retains the created visit ID and selected Trip ID. `retryAssociation()` retries only the relationship. Clearing an ordinary form error must not reset a partial-success state. The saved visit remains independent of the Trip.

Optional post-registration actions must not invalidate an already successful registration. See [Trip Associations](trip-associations.md).

### Edit

Country Details opens the existing visit for editing. The repository serializes only supplied changes and rejects an empty change map. `EditCountryVisitCubit` rejects an empty identifier, empty changes and attempts to clear required date fields. It prevents duplicate submissions and maps API failures to a recoverable error state.

The backend validates the complete proposed visit, including any associated cities, before saving. The API supports changing the country code as well as dates; this does not imply that every edit form exposes country selection.

### Delete

Deletion requires confirmation in the UI and targets the individual visit UUID. Canceling leaves the record intact. `DeleteCountryVisitCubit` prevents repeated submissions while deleting or after success and supports retry after failure.

Deleting a visit removes its Trip associations and clears the optional parent reference on associated city visits. It does not delete the city visits, shared catalog country, residences, wishlist or Trips. Been status disappears only when no explicit country visits remain.

## Relationships and transactional updates

A city visit may explicitly reference a compatible country visit in the same country. The relationship is independent of Trip membership. Creating a city visit does not implicitly register a country visit.

If a city visit requires wider country-visit dates, the application can propose an expansion for explicit confirmation. The conditional repository update matches the owner, visit ID, both expected dates and both expected precisions. A stale proposal cannot overwrite a changed range. The caller owns the transaction.

Ordinary country-visit PATCH requests use `update_country_visit_record` in `app/services/country_visit_writes.py`:

1. Open a SQLite write transaction using `BEGIN IMMEDIATE`.
2. Load the visit by owner and UUID.
3. Resolve the proposed dates and precisions from the supplied changes and existing values.
4. Check the requested catalog country if it changes.
5. Load the owner's associated city visits and validate each against the proposed country and date range.
6. Flush and refresh the updated visit; the transaction helper commits on success or rolls back on failure.

A change that excludes an associated city visit or moves the parent to an incompatible country is rejected with HTTP 422. The operation does not silently expand dates, detach cities or rewrite city history.

A visit can belong to several Trips through explicit associations. Deleting a Trip removes its links, not its visits. Country-associated Trips include relationships through country visits and city visits in that country. Flight routes do not establish country visitation.

See [Cities](cities.md), [Trips](trips.md) and [Trip Associations](trip-associations.md).

## REST API

All endpoints below are relative to `/api/v1` and require `CurrentApiUser`, including the shared catalog reads. Web cookie and mobile Bearer authentication are supported through the common API dependencies.

| Method | Path | Success | Purpose |
| --- | --- | --- | --- |
| GET | `/countries` | 200 | Complete catalog, ordered by name then code |
| GET | `/countries/{code}` | 200 | Country by normalized alpha-2 code |
| GET | `/countries/{code}/trips` | 200 | User's explicitly associated Trips |
| GET | `/country-visits` | 200 | User's visits, newest creation first, UUID descending as tie-breaker |
| POST | `/country-visits` | 201 | Create an independent visit |
| PATCH | `/country-visits/{visit_id}` | 200 | Update an owned visit |
| DELETE | `/country-visits/{visit_id}` | 204 | Delete an owned visit |

List responses contain `items` and `total`; the country and visit lists are not paginated. Country responses contain `code`, `name`, `alpha3_code` and `continent`. Visit responses contain `id`, `country_code`, `started_on`, `ended_on`, `started_on_precision`, `ended_on_precision`, `created_at` and `updated_at`.

Example creation request:

```json
{
  "country_code": "PT",
  "started_on": "2025-06-01",
  "started_on_precision": "month",
  "ended_on": "2025-06-15",
  "ended_on_precision": "day"
}
```

Creation and update schemas forbid extra fields, including client-supplied ownership or portable identity. Country codes are trimmed, uppercased and checked for two ASCII letters before catalog lookup. PATCH requires at least one supplied field and rejects a null country code.

| Status | Meaning |
| --- | --- |
| 401 | Authentication missing or invalid |
| 403 | Cookie-authenticated write rejected by origin protection |
| 404 | Unknown country or missing/inaccessible visit |
| 422 | Invalid payload, date range or incompatible city association |

Ownership is derived from authentication. Missing visits and visits belonging to another user receive the same not-found response. See [API Design](../architecture/api-design.md) and [Security](../architecture/security.md).

## Implementation boundaries

| Backend path under `backend/app/` | Responsibility |
| --- | --- |
| `models/country.py`, `models/country_visit.py` | Persistence and constraints |
| `schemas/countries.py`, `schemas/country_visits.py` | API contracts |
| `api/countries.py`, `api/country_visits.py` | HTTP endpoints |
| `repositories/countries.py`, `repositories/country_visits.py` | Catalog reads and owner-scoped visit persistence |
| `services/country_visit_writes.py` | Atomic updates with relationship validation |
| `services/country_visit_date_expansion.py` | Confirmed date expansion |
| `domain/city_country_visit_association.py` | Shared association rules |
| `domain/visit_dates.py`, `domain/visit_date_constraints.py` | Date semantics and constraints |

Simple creation and deletion use repository-owned commits. Repository creation and update also support caller-owned transactions through `commit=False`. Conditional date updates never commit independently.

Flutter country components live under `lib/features/explore/`. `CountriesRepository` defines catalog and visit operations; `ApiCountriesRepository` implements them with Dio, shared date serialization and API error mapping. `ExploreCubit` supplies the shared country history, while add, edit and delete Cubits manage individual mutations. `CountryTripsCubit` manages associated Trip data separately. Country Details composes these sources with city, residence and wishlist state.

## Map and Statistics

Map and Explore project existing personal records onto shared geography. Changing map visibility does not persist visits. Statistics distinguishes explicit visited countries from broader explored-country measures that can include residences. Neither flight arrival nor city visitation automatically establishes Been status.

See [Map](map.md) and [Statistics](statistics.md).

## Testing

Existing backend regression tests include:

| Test module | Coverage |
| --- | --- |
| `test_country_catalog.py` | 249 entries, unique identifiers, migration seed consistency and required continent |
| `test_country_visit_model.py` | Multiple visits, required dates, valid ranges, foreign keys and user deletion |
| `test_country_visits_api.py` | Web/mobile CRUD, ownership, CSRF, normalization, partial dates, PATCH semantics, associated-city validation and preservation on deletion |
| `test_country_visit_conditional_update.py` | Expected-state matching, stale dates and precision, ownership, rollback and competing writers |

Flutter tests under `test/features/explore/` cover repository serialization, date validation, summaries, aggregation and filters. The add/edit/delete Cubit suites cover validation, duplicate-submission guards, API failures, retry and responses after closure. Add-visit tests also cover explicit Trip association and preservation of a saved visit after association failure.

`country_details_page_test.dart` covers navigation, visit editing, deletion confirmation, keeping details open after the final deletion, preselected-country registration, tab switching, distinct cities, associated Trip counts, retry and refresh after returning from Trip Details. Compatibility tests for incomplete read-model dates do not change the required-date write contract.

## Related documentation

- [Explore](explore.md)
- [Cities](cities.md)
- [Residences](residences.md)
- [Wishlist](wishlist.md)
- [Trips](trips.md)
- [Trip Associations](trip-associations.md)
- [Domain Model](../architecture/domain-model.md)
- [Database](../architecture/database.md)
