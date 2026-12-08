# Statistics

Statistics provides a read-only view of personal travel history, using existing visits, residences, flights and Trips. It neither creates travel records nor changes their associations.

## Implementation status

| Milestone | Status |
|---|---|
| M8.1: Foundation | Implemented |
| M8.2: Overview | Implemented |
| M8.3: Geography | Implemented |
| M8.4: Aviation | Implemented |
| M8.5: Trips | Implemented |
| M8.6: Hardening and regression review | Audit completed; final verification pending |

## Navigation

Statistics opens on Overview. A pinned, non-scrollable selector switches between Overview, Geography, Aviation and Trips. All four options remain visible on narrow screens. Selection is local UI state; the selector exposes selected-button semantics and respects reduced-motion settings.

## What Statistics counts

Different views answer different questions. A country where someone lived can count as explored without being recorded as a visit. A flight through an airport cannot establish a visit.

| Concept | Source | Counting rule |
|---|---|---|
| Visited (Been) | `CountryVisit`, `CityVisit` | Explicit visits only. Multiple visits may contribute to frequency rankings. |
| Lived | `Residence` | Residence history, without creating visit records. |
| Explored | Visits and relevant residences | Unique destinations, deduplicated across both sources. |
| Wish | `WishlistEntry` | Excluded from visited and explored totals. |
| Completed flight | `Flight` with `status = "flown"` | Included in historical aviation metrics. |
| Planned flight | Non-completed flight | Excluded from completed-flight counts and historical distance totals. |
| Trip | Stored `Trip` record | Counted as a registered Trip, regardless of inferred completion. |

Linking one visit or flight to multiple Trips does not multiply global totals. Where a metric is explicitly Trip-specific, the same associated record may contribute once to each relevant Trip.

## Overview

The Overview combines three sections: World Exploration, summary metrics with Travel Over Time, and Travel Highlights. The other three tabs provide more detailed views.

### World Exploration

Country coverage counts each country once when the user has an explicit country visit or a qualifying residence in that country. The percentage for a region is:

```text
unique explored countries in region / supported countries in region * 100
```

The denominator comes from the Country catalog rather than a hardcoded total. The denominator includes all catalog entries, including territories. A user with no eligible records has zero coverage, which is a valid empty result.

The Overview presents World and continent cards in a horizontally swipeable carousel. Neighboring cards remain partly visible, and navigation wraps between World and the continent cards. Counts and percentages represent the selected scope. Residence history can affect coverage; wishlist entries and flights do not.

### Summary metrics

The Overview shows six figures:

| Metric | Calculation |
|---|---|
| Countries explored | Distinct countries with a country visit or residence. |
| Cities explored | Distinct cities with a city visit or city-scoped residence. |
| Continents explored | Distinct continents of explored countries, using the Country catalog. |
| Completed flights | Number of flights with `status = "flown"`. |
| Trips | Number of recorded Trips, without assuming they are completed. |
| Approximate flight distance | Sum of estimated great-circle distances of completed flights with both airport coordinates available. |

Flight distance is estimated from airport coordinates using shared geographic-distance logic. It is not actual flown mileage or a GPS track. A completed flight without usable coordinates still contributes to the flight count but not to the distance sum. The backend also reports `flights_with_distance` so consumers can distinguish a complete distance estimate from one with missing legs.

### Travel Over Time

Four selectable metrics group activity by calendar year:

| Metric | Year assigned | Exclusions |
|---|---|---|
| Countries | Earliest **explicit CountryVisit** year for each country. | Residences, wishlist entries and repeat visits after the first recorded year. |
| Cities | Earliest **explicit CityVisit** year for each city. | Residences, wishlist entries and repeat visits after the first recorded year. |
| Flights | Departure year of each completed flight. | Planned flights and flights without a usable departure year. |
| Trips | Recorded start year of each Trip. | Trips without a usable start year. |

This rule differs from the earlier M8.1 foundation description, which considered residences when determining the earliest *exploration* year for countries. The M8.2 Overview chart uses the earliest **explicit visit** year instead. The current implementation uses explicit visits only.

Year-precision dates can contribute to a yearly chart. The application must not invent a day or month, infer a missing year from a related Trip, or treat the first *recorded* visit as proof of the user's first real-world visit.

The API ordering is ascending by year; the Overview displays years newest first. Metric selectors change the chart, and values appear inside the bars. A year without an eligible event must not become a fabricated historical event. Gap-year rendering and empty-state labels should remain consistent with the implementation.

### Travel Highlights

Highlights contains nine informational cards, grouped into three categories. Each category has three cards. Switching categories uses the data already loaded rather than triggering another request. The cards do not currently navigate to source records.

**Geography**

| Card | Calculation |
|---|---|
| Most Visited Country | Country with the most explicit `CountryVisit` records. |
| Most Visited City | City with the most explicit `CityVisit` records. |
| Countries Lived In | Distinct countries with at least one residence. |

Repeat visits increase visit-frequency rankings, but residences do not. The ranking uses deterministic tie-breaking; its exact secondary ordering belongs to the backend implementation.

**Aviation**

| Card | Calculation |
|---|---|
| Most Used Airport | Most departure and arrival movements across completed flights. |
| Most Flown Airline | Most completed flights with the same normalized airline identity/name. |
| Longest Flight | Largest estimated great-circle distance between endpoints of a completed flight. |

A completed flight normally contributes a departure and an arrival airport movement when both are known. Missing airline information excludes a flight from the airline ranking, but not from other eligible flight totals. Airline names are normalized case-insensitively. Missing coordinates exclude a flight from distance rankings without excluding it from completed-flight counts. Longest Flight is an estimated geographic leg, not a measured flight path.

**Trips**

| Card | Calculation |
|---|---|
| Trip with Most Destinations | Distinct associated cities plus associated countries not already represented by those cities. |
| Trip with Most Flights | Number of explicitly associated flights, whether completed or planned. |
| Longest Trip | Inclusive calendar-day duration of Trips with exact day-precision start and end dates. |

A country represented by an associated city is not counted again as a separate destination in the same Trip. Repeated visits to one destination also count once within that Trip. A flight associated with two Trips can count toward each Trip's ranking, but never becomes two flights in the global total.

Longest Trip uses:

```text
(end calendar date - start calendar date) + 1 day
```

Trips missing an endpoint or using year/month precision are ineligible for an exact-day duration ranking. Missing data is shown as an empty result rather than an invented winner.

## Geography

Geography reuses the Overview response for world and continent coverage and explored country, city and continent counts. It adds rankings, chronological milestones, residence history and global wishlist summaries.

### Country and city rankings

The API returns up to five countries and five cities, ordered by explicit visit count descending, with deterministic destination-identifier tie-breaking. Residence records, wishlist entries and Trip membership do not increase visit counts. City results include country context. The UI presents destination names, flags, counts and proportional bars.

### Geographic milestones

Four milestones describe the first country, latest new country, first city and latest new city. Latest new means the destination whose first recorded visit was most recent, not the most recent repeat visit.

`app/domain/geographic_milestones.py` handles day, month and year precision using possible calendar-date intervals. For a destination with multiple visits, the earliest possible first visit is the minimum lower bound and the latest possible first visit is the minimum upper bound across its visits.

A destination is provably first only if its upper bound precedes every other destination's lower bound. It is provably latest-new only if its lower bound follows every other destination's upper bound. A single eligible destination qualifies for both milestones. Equal or overlapping bounds may prevent a unique selection.

| Status | Meaning |
|---|---|
| `known` | A unique destination can be identified. |
| `ambiguous` | The available dates cannot establish a unique destination. |
| `unavailable` | No eligible explicit visits exist. |

For example, a country first visited in 2020 and another first visited in June 2020 cannot be ordered reliably. A known destination can still have an uncertain date. The response preserves `date` and `precision` only when an original visit interval matches the calculated first-visit interval; otherwise it can provide `earliest_possible` and `latest_possible` without fabricating precision.

Residences, wishlist entries, flights and Trip associations do not establish milestones. The UI displays uncertainty explicitly.

### Residences and global wishlist

The personal-details response contains two independent groups:

| Group | Fields and meaning |
|---|---|
| `residences` | `country_count`, `city_count`, `residence_count`, and `countries` with known cities grouped under each country. |
| `wishlist` | `country_count`, `city_count`, `countries` and `cities`, representing explicit global wishlist entries. |

Repeated residences increase the record count but not distinct country or city counts. A country-only residence contributes no city. A wishlisted city does not implicitly add a country wishlist entry. Trip-specific planned destinations are excluded. The UI uses compact destination previews, including up to five countries and five cities for the wishlist.

## Aviation

All historical aviation metrics use completed flights (`status = "flown"`). Planned flights remain excluded even if their dates, times and airports are fully populated.

### Aviation overview

The general Overview supplies completed flight count and estimated distance. The dedicated aviation response adds `airports_used`, `airlines_flown`, `routes_flown`, `flight_time_minutes` and `flights_with_duration`.

Airports are distinct departure or arrival airports. Routes are undirected airport pairs. Catalog and manually entered airline names are normalized to avoid duplicate airline identities; unknown airlines do not contribute to airline counts.

Duration represents timezone-aware elapsed time between recorded departure and arrival, not measured airborne time. Missing or invalid temporal information, including ambiguous or nonexistent daylight-saving local times, is excluded from duration calculations. The flight remains eligible for other metrics. The duration coverage count distinguishes incomplete data from complete totals.

### Aviation rankings

Each ranking returns at most five entries, with deterministic ordering for ties.

| Ranking | Unit |
|---|---|
| Airports | Departure and arrival movements |
| Airlines | Completed flights grouped by normalized airline name |
| Routes | Completed flights between an unordered pair of airports |

Airport results include identifiers, names, display codes and optional country context. Missing airport codes or country metadata do not automatically exclude otherwise eligible records. Unknown airlines are omitted from airline rankings only.

### Flight records

The records endpoint selects four independent extremes: `longest_flight`, `shortest_flight`, `longest_flight_time` and `shortest_flight_time`. Distance and duration eligibility are independent. Each result includes the flight UUID, departure date, departure and arrival airport details, and the relevant distance or duration. Unavailable results are `null`.

Distance uses estimated great-circle kilometres; duration uses valid timezone-aware elapsed minutes. Ties prefer the earliest departure date. The distance selection logic is shared with the Longest Flight highlight.

### Annual flight activity

Completed flights are grouped by departure year. Each year contains `year`, `flights`, `distance_km` and `flights_with_distance`. Results are newest first. Annual distances are rounded to one decimal place in the API, as are Overview and distance records.

The UI displays annual cards with flight counts, bars scaled to the highest annual count, distance and an incomplete-distance coverage message where needed. No eligible flights produce an empty state. The annual flight aggregation is shared with the general Timeline so the flight counts agree.

## Trips

Trip statistics measure organization of travel records, not proof of completed journeys. They use explicit associations and never infer membership from matching dates.

### Trip overview

| Field | Meaning |
|---|---|
| `total_trips` | All user-owned Trips. |
| `dated_trips` | Trips with at least one recorded start or end date. |
| `countries_across_trips` | Distinct countries represented by associated country and city visits across all Trips. |
| `trips_with_flights` | Distinct Trips with at least one associated flight, planned or completed. |

Unassociated records do not contribute to association-based metrics. Countries are deduplicated across Trips for the overview total.

### Trip records

| Field | Eligibility and selection |
|---|---|
| `longest_trip` | Greatest inclusive duration with both dates at day precision. |
| `shortest_trip` | Smallest inclusive duration with both dates at day precision. |
| `most_countries_trip` | Greatest number of distinct countries represented by associated country or city visits. |
| `most_flown_flights_trip` | Greatest number of explicitly associated completed flights. |

A same-day Trip lasts one day. Missing or partial dates exclude a Trip from duration records, but not association records. Association records require at least one qualifying association. Duration ties prefer earliest start then Trip UUID; association ties prefer earliest known start then Trip UUID. Unknown start dates remain eligible for association records. Missing winners are `null`. Association responses preserve optional start dates and precision.

The dedicated country record differs from Most Destinations in Highlights: it counts countries, not cities plus uncovered countries. The completed-flight record also differs from Most Flights in Highlights, which includes planned flights.

### Trip activity

Trip Activity reuses `/statistics/timeline` and its `trips` field. It includes Trips with a recorded start year at any supported precision, including future Trips. End-only and undated Trips are excluded. The chart orders years ascending, omits years with zero Trips and scales bars to the maximum annual count. No qualifying years produce an informative empty state.

### Trip insights

| Field | Calculation |
|---|---|
| `average_countries_per_trip` | Sum of distinct associated countries per Trip divided by all Trips. |
| `average_flights_per_trip` | Sum of distinct associated flights per Trip divided by all Trips, including planned flights. |
| `trips_without_dates` | Trips with neither start nor end date. |
| `trips_with_completed_flights` | Distinct Trips with at least one associated completed flight. |

Both averages include Trips without associations in the denominator. The same record may contribute independently to different Trips. Averages use Decimal with `ROUND_HALF_UP` to two decimal places and return numeric values; no Trips yields zero. The undated count complements `dated_trips`.

## Backend architecture

Statistics derives results from existing records rather than maintaining separate historical counters. The API router is `backend/app/api/statistics.py`; response schemas are in `app/schemas/statistics*.py` and aggregation services in `app/services/statistics*.py`.

| Module or group | Responsibility |
|---|---|
| `statistics.py` | Coverage, Overview and Timeline |
| `statistics_highlights.py` | Cross-domain highlights |
| `statistics_geography_*` | Rankings, milestones and personal details |
| `statistics_aviation_*` | Aviation overview, rankings, records and activity |
| `statistics_flight_activity.py` | Shared annual flight aggregation |
| `statistics_trip_*` | Trip overview, duration and association records, insights |
| `app/domain/geographic_distance.py` | Shared great-circle distance |
| `app/domain/geographic_milestones.py` | Pure partial-date milestone rules |

Shared Trip association functions (`get_trip_country_codes_by_trip`, `get_trip_flight_ids_by_trip`) centralize membership aggregation. Duration records are reused by Highlights and Trip Records. The backend owns counting, eligibility and ranking rules; Flutter consumes typed results rather than recalculating them independently.

## REST API

All endpoints below are GET requests under `/api/v1/statistics`. They use `CurrentApiUser` and `DatabaseSession`, passing the authenticated user's ID to the corresponding service. None accepts a client-supplied user ID or filtering parameters.

| Path | Response model |
|---|---|
| `/geography/coverage` | `GeographicCoverageResponse` |
| `/overview` | `StatisticsOverviewResponse` |
| `/timeline` | `StatisticsTimelineResponse` |
| `/highlights` | `StatisticsHighlightsResponse` |
| `/geography/rankings` | `GeographyRankingsResponse` |
| `/geography/milestones` | `GeographyMilestonesResponse` |
| `/geography/personal-details` | `GeographyPersonalDetailsResponse` |
| `/aviation/overview` | `AviationOverviewResponse` |
| `/aviation/rankings` | `AviationRankingsResponse` |
| `/aviation/records` | `AviationFlightRecordsResponse` |
| `/aviation/activity` | `AviationActivityResponse` |
| `/trips/overview` | `TripStatisticsOverviewResponse` |
| `/trips/records` | `TripRecordsResponse` |
| `/trips/insights` | `TripInsightsResponse` |

Overview contains `exploration` (world and continent coverage) and `summary` (six headline metrics plus `flights_with_distance`). Coverage contains `explored`, `total` and `percentage`, with continent names in the continental entries. Percentages are rounded to two decimals; a zero denominator returns zero. Timeline returns ascending `years` with `year`, `new_countries`, `new_cities`, `flights` and `trips`. Only years represented by eligible events are returned, with absent metrics zero-filled within those years. Highlights returns `geography`, `aviation` and `trips` groups with nullable individual records where applicable.

## Flutter architecture

The feature lives in `frontend/lib/features/statistics/`, divided into `domain`, `data`, `application` and `presentation`.

`StatisticsRepository` exposes 13 typed read methods. `ApiStatisticsRepository` uses the shared Dio `ApiClient`, parses JSON into domain models, rejects missing response bodies and maps Dio failures through `ApiErrorMapper`. The standalone coverage endpoint is not called directly by this repository because Overview already includes coverage.

`StatisticsPage` creates `StatisticsOverviewCubit` once for the page. Overview, Geography and Aviation reuse its response; Trips has independent sections. Dedicated Cubits load timeline, highlights, rankings, milestones, personal details, aviation metrics and Trip metrics. Trip Activity and Travel Over Time reuse the same repository method and Cubit class but instantiate separate Cubits; this is not a shared cache.

Sections provide loading, error, retry and empty-data presentations. Retry calls the relevant Cubit's refresh method. A failed refresh can currently hide previously loaded content. Tab changes can recreate section widgets and trigger additional requests.

Profile also reuses the Overview repository contract for personal statistics.

## Preferences and known limitations

The M9 preferences are stored independently of Statistics. Their integration is not yet complete:

| Preference | Current Statistics behavior |
|---|---|
| Distance unit (`km`, `mi`) | API distances and UI labels remain in kilometres. The shared `DistanceFormatter` is not yet used by Statistics. |
| Country counting (`un195`, `un197`, `all_territories`) | Coverage uses the full Country catalog regardless of preference. |
| Continent assignments | Coverage uses `Country.continent`, not personal overrides. |

Estimated distance is not an actual flight track. Partial dates and incomplete aviation metadata limit some records. Deferred work includes preserving loaded content after refresh errors, persistent navigation and explicit cross-feature invalidation, and further accessibility and cross-platform layout checks.

## Privacy and data integrity

Statistics exposes sensitive personal history and is private by default. All personal queries and joined association records must remain scoped to the authenticated user. Aggregation must not create visits from airport transit, infer Trip associations or modify source records. Future sharing requires explicit authorization rules.

## Testing and regression review

Backend coverage is concentrated in `tests/test_statistics_api.py`. Existing tests cover authentication (including mobile), cross-user isolation, unique coverage, first-visit years, ranking limits and ties, partial-date uncertainty, residence and wishlist separation, planned-flight exclusion, missing metadata, timezone and DST cases, duration eligibility, Trip association deduplication, half-up rounding and consistency across Highlights, Rankings, Records and Timeline.

Flutter tests under `test/features/statistics/` cover models, Cubits, page and section widgets, summary metrics and Trip overview. Profile integration tests cover its statistics Cubit and widget.

M8.6 added regression coverage for ownership boundaries and ranking/highlight consistency. Final closure requires recorded backend pytest and Ruff results, Flutter tests and static analysis, and manual responsive and accessibility checks. The audit is complete, but final verification remains pending.

## Related documentation

- [Architecture overview](../architecture/overview.md)
- [Backend architecture](../architecture/backend.md)
- [Frontend architecture](../architecture/frontend.md)
- [Domain model](../architecture/domain-model.md)
- [API design](../architecture/api-design.md)
- [Security](../architecture/security.md)
- [Explore](explore.md)
- [Residences](residences.md)
- [Flights](flights.md)
- [Trips](trips.md)
- [Trip associations](trip-associations.md)
- [Map](map.md)

Structural and behavioral diagrams will be maintained as editable Draw.io sources with SVG exports when diagram work begins. See [diagram conventions](../diagrams/README.md).
