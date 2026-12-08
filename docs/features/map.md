# Map

Map presents personal travel history geographically. Unlike Explore, which manages records, Map focuses on spatial relationships and geographic discovery. It is an authenticated, read-only projection of existing records, rendered with MapLibre in two dimensions.

Searching, selecting, filtering and moving the camera never create visits, residences, wishlist entries, flights or Trip associations. Catalog destinations can be selected without any personal history.

## Data and ownership

Map uses existing authenticated repositories rather than a dedicated backend Map endpoint or persistence model. Personal records remain scoped to the current user; geographic and aviation catalogs provide shared reference data.

| Input | Projection |
| --- | --- |
| Country visits | Visited country codes |
| City visits | City markers and visit counts |
| Residences | Lived countries and city residence counts |
| Wishlist entries | Country and city wishlist visualization |
| Completed flights | Used airports and unique airport connections |
| Country, city and airport catalogs | Geographic identity, coordinates and search |
| Bundled country geometry | World polygons, highlights and camera bounds |

Map does not infer a country visit from a city marker or airport transit. Trips do not own the records displayed on Map. See [Domain Model](../architecture/domain-model.md) and [REST API Design](../architecture/api-design.md) for ownership and API contracts.

## Application structure

The feature lives under `frontend/lib/features/map/`.

- `application/`: `MapCubit`, `MapState`, search orchestration, projections, visibility and camera calculations.
- `domain/`: read-only geographic models and selection identities.
- `data/`: bundled geometry access.
- `presentation/`: Map page, `TravelMap`, toolbar, overlays and contextual panels.
- `map_panel_layout.dart`: shared responsive panel dimensions used by presentation and camera framing.

The authenticated shell opens `MapPage` without its outer SafeArea so the page can manage its own overlay insets. Renderer controllers and camera state belong to presentation, not persisted travel history.

## Loading and refresh

`MapCubit` coordinates geographic and aviation projections. The initial destination status is Visited. Geographic loading and flight geography loading have separate failure boundaries. An aviation failure does not prevent the geographic map from being used.

Previous successful projections survive refresh failures. A successful empty result replaces the previous projection; it is not equivalent to data that has never loaded. Generation checks prevent obsolete asynchronous results from replacing newer state or publishing after the cubit closes.

Completed-flight loading traverses all result pages, not only the first page. Airport and route projections are published together. Filters and selection changes operate on loaded data rather than requesting or modifying travel records.

The projections are assembled from separate repository calls; they should not be interpreted as a single transactional database snapshot.

## Countries

`MapCountryData` contains immutable sets of visited, lived and wishlist country codes. A separate set identifies countries containing wishlisted cities.

Visited requires an explicit country visit. Lived includes country-level and city-level residences. Wishlist highlighting includes both explicit country entries and countries containing wishlisted cities. This last rule is specific to geographic visualization: it does not create an explicit country wishlist entry or change the counting rules used elsewhere.

Country previews preserve these distinctions. `buildMapCountryPreview` counts explicit visits and residence records for the selected country, reports direct wishlist membership and separately reports wishlisted cities.

The world renderer loads `assets/geo/world_countries_complete.geojson` through `WorldGeoJsonRepository`. Highlight and selection sources extract features by country code. Unknown codes do not produce invented geometry.

Direct country taps frame the relevant geographic polygon using the tapped coordinates. Country search instead frames the representative main region, selecting the largest polygon rather than including distant islands in the same view. Small countries receive minimum camera dimensions. The country panel offers navigation to existing country details.

## Cities

`MapCityData` represents one catalog city, identified by its numeric ID rather than its name. Multiple visits and residences contribute counts to the same marker; wishlist membership remains independent. Country-only records do not produce city markers.

Catalog resolution is batched at the 200-ID API limit. Missing cities and invalid coordinates are omitted from the geographic projection. City GeoJSON uses Point features and deterministic catalog-ID ordering.

The active destination status determines normal city visibility. A selected personal city can remain visible outside that filter. Search can also select a catalog-only city using a temporary marker. When personal city data exists, it takes precedence over catalog-only presentation and the temporary marker is suppressed to avoid duplicating the selected marker.

`buildMapCityPanelData` uses personal counts when available; otherwise a valid `city:<id>` search destination supplies identity with zero counts and no wishlist status. These fallback values describe the available projection, not an independent query of the user's history.

## Airports

Airport usage comes exclusively from completed flights (`FlightStatus.flown`). Planned flights do not contribute. The projection groups arrivals and departures by airport catalog ID, deduplicates flight IDs and excludes airports without usable coordinates. Airport usage is independent of visited countries and cities.

Normal airport markers are filtered for visual separation from visible city markers. `calculateVisibleMapAirports` uses a minimum center separation of 32 logical map pixels, calculated in Web Mercator with a 512-pixel tile size, longitude wrapping and latitude clamping. The calculation includes a selected city even when it is outside the active status filter. It runs when relevant data changes and when the camera becomes idle.

A selected used airport is removed from the normal airport source and rendered separately. Selected airports remain visible regardless of normal airport visibility or city collisions. Unused catalog airports have a distinct selection appearance.

The airport panel distinguishes loading, failure and a successfully loaded projection with no recorded flights. It must not infer that an airport is unused merely because flight geography has not loaded.

## Flight connections

`MapFlightRoute` represents an undirected connection between two distinct airport IDs. The stable route ID uses the ordered pair, such as `10:20`. Repeated flights and opposite directions share one connection, while individual flight records retain their original direction, departure date and available flight metadata.

The projection excludes planned flights, duplicate flight IDs and invalid or same-airport connections. Individual flights are ordered newest first, with a stable flight-ID tie-breaker. Route collections are immutable and deterministic.

`buildMapFlightRouteGeoJson` reuses `FlightRouteGeometry` from the aviation domain. It produces one MultiLineString feature per drawable connection, with `route_id`, `first_airport_id` and `second_airport_id` properties. Missing or invalid endpoints and geographically degenerate routes are omitted. Coordinates follow GeoJSON longitude/latitude order. Antimeridian crossings are split at opposite representations of the longitude boundary, using interpolation between sampled great-circle points.

These lines approximate great-circle connections, not actual aircraft trajectories. Flight frequency does not affect normal line weight. A separate wider hit-testing layer makes thin routes easier to select.

Selected-route geometry is extracted from the complete route collection by ID, without recalculating the route. It remains available when the normal route layer is hidden. The contextual panel shows airport codes and names, completed-flight count and individual flight history with direction, date, flight number and available airline name. Missing airport metadata has a textual fallback. The panel uses a single scrollable content area.

## Search and selection

`MapSearchCubit` and `MapSearchService` coordinate catalog search independently of personal travel filters. Search covers countries, cities and airports. Country matching includes names and ISO codes; city and airport results come from their existing catalog repositories.

Queries are normalized and debounced. Empty queries do not access repositories. Successful country catalog loads are reused; failed loads can be retried. Results arrive progressively, so a slow or failed airport lookup does not prevent other successful categories from being displayed. Failure across all categories produces a retryable search error. Clearing or changing the query invalidates older responses.

`MapSearchDestination` identifies results with type-prefixed IDs (`country:`, `city:`, `airport:`). Country focus uses polygon geometry; city and airport focus requires finite coordinates within geographic bounds. Search selections do not create personal records.

Map maintains a contextual geographic selection independently of the active destination filter. Selecting another entity replaces the previous selection. Clearing selection removes its contextual emphasis. Repeated explicit search focus requests use an incrementing request ID so the same destination can be focused again.

Direct map hit testing prioritizes temporary search markers, used airports, cities, flight routes and finally country polygons. Tapping outside a country when no higher-priority feature is hit clears the selection. Route selection does not require a camera animation.

## Filters and overlays

The toolbar contains search, an exclusive Visited/Lived/Wishlist status selector and independent layer visibility controls for Countries, Cities, Airports and Flight routes. All layers are visible initially. The status selector affects normal country and city projections; aviation history remains independent.

Hiding a normal layer does not remove its selected feature. These controls are presentation state, not record mutations. There is no combined All status mode.

Search and the layer popover coordinate their open state. The toolbar supports compact filter labels below 390 logical pixels when compaction is allowed. Overlay layout accounts for available viewport, safe areas, keyboard and contextual panel space.

## Contextual panels and camera

`MapContextPanelShell` provides a shared draggable bottom panel or right-side panel. In landscape with width at least 600 logical pixels, the side panel occupies 42% of viewport width, clamped to 300–390 pixels before outer padding. Otherwise the bottom panel starts at 42% height, compacts to 25%, expands to 85% and can be dragged closed. A change of selection resets content scroll without resizing the panel.

Country camera focus uses shared panel-aware padding, a maximum calculated zoom of 5.0 and an additional 0.35 zoom reduction, animated over 1400 ms on native platforms. City and airport focus uses zoom 4.5 and a 900 ms native animation. In side-panel layouts the point camera center is offset to place the destination in the available map area. Portrait point focus preserves the unshifted center.

Camera calculations do not alter the geographic coordinates stored in catalogs.

## Renderer lifecycle

`TravelMap` uses a theme-derived `CountryMapStyle` and bundled world geometry. The core map does not require external basemap tiles. Initial camera placement comes from the viewport calculation; minimum zoom is 1.0, with initial pitch and bearing zero.

Separate GeoJSON sources represent world geometry, normal highlights, selected country, cities, selected city, temporary search selection, airports, flight routes and selected route. Style replacement preserves the existing map controller and camera while recreating style-dependent sources and layers.

The renderer tracks desired and applied serialized GeoJSON. Per-source synchronization guards prevent overlapping updates to the same source, and loops apply changes received during an asynchronous update. Style generation checks reject obsolete controller results. Most source synchronization paths explicitly retry against a replacement style after an older update finishes.

World geometry loading and layer initialization have loading indicators. A world-map failure displays an error message. Source-update and camera failures are logged; they do not mutate personal history. Renderer recovery and rapid style replacement warrant platform-level regression testing.

## Privacy and performance

Personal data is obtained through authenticated repositories; backend ownership checks remain the security boundary. Map projections do not introduce a public sharing surface or separate location tracking. Catalog searches may reach the configured BeenAround server, but the bundled world map does not depend on third-party tile requests.

Deterministic projections, catalog-ID deduplication, batched city resolution, route aggregation and source-level synchronization reduce unnecessary rendering work. Airport catalog search benefits from the existing SQLite FTS5 search strategy described in [Flights](flights.md). Large histories still require loading and projecting all completed flights, and airport collision checks compare airports against visible cities. These costs should be measured before introducing additional caching or indexing.

## Tests

The Flutter suite under `test/features/map/` covers country geometry and assets, country/city/airport projections, flight aggregation and antimeridian geometry, loading and stale-result handling, progressive search, independent visibility controls, selected-feature exceptions, camera calculations, responsive overlays and contextual panels.

Representative files include `map_cubit_test.dart`, `map_search_cubit_test.dart`, `map_flight_route_geojson_projection_test.dart`, `map_airport_selection_integration_test.dart`, `map_context_panel_shell_test.dart` and `map_toolbar_responsive_test.dart`.

Run the feature suite from the frontend directory:

```sh
flutter test test/features/map
```

Pure projection and widget tests do not replace native renderer validation. Exercise style changes, selection, layer toggles, camera movement and overlapping markers on supported platforms.

## Scope limits

The Map MVP does not include a 3D globe, satellite or terrain layers, actual flight-path tracking, route playback, frequency-weighted routes, timeline filtering, offline tile downloads, collaborative maps or public sharing. Named navigation between separated country regions remains outside the current scope. Android/Web interaction validation, accessibility and large-history profiling require dedicated verification.

## Related documentation

- [Frontend Architecture](../architecture/frontend.md)
- [Explore](explore.md)
- [Countries](countries.md)
- [Cities](cities.md)
- [Residences](residences.md)
- [Wishlist](wishlist.md)
- [Flights](flights.md)
- [Trip Associations](trip-associations.md)
- [Statistics](statistics.md)
- [Privacy](privacy.md)
