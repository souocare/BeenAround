# ADR-0006: MapLibre and Geographic Rendering Strategy

- **Status:** Accepted
- **Decision date:** Unknown (retrospective record)
- **Recorded:** 2026-11-22
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround needs an interactive geographic view of country and city visits, residences, wishlist destinations and aviation history. The renderer must support polygons, markers, routes, feature selection and camera control across the intended Flutter platforms without becoming responsible for personal travel records.

M0.7, completed on 2026-10-21, evaluated MapLibre in a standalone prototype. The development record reports successful manual rendering of local GeoJSON polygons, borders, routes and markers on Web and iOS. Android was not validated in that prototype. M7.1–M7.7 subsequently adopted MapLibre for the application Map and completed the initial Map MVP scope.

## Decision

Use MapLibre for interactive geographic rendering and bundled Natural Earth geometry for country boundaries. Keep geographic identity, personal records, business rules and persistence outside the renderer. Preserve the option to introduce compatible base-map styles and tile providers later, without requiring an external tile service for the initial Map.

### Rendering and domain boundaries

MapLibre manages style sources, layers, hit testing and camera interaction. Flutter application logic builds geographic projections from existing authenticated repositories. The backend remains authoritative for personal records and ownership.

A map interaction must not implicitly register a visit, create a residence, change a wishlist or associate a record with a Trip. Country geometry does not establish catalog identity, sovereignty or the meaning of a visited country. These concerns remain governed by the [Geographic Catalog Strategy](0003-geographic-catalog-strategy.md) and [Domain Model](../architecture/domain-model.md).

### Local geometry and base-map infrastructure

Use locally prepared Natural Earth country geometry. The historical data preparation strategy identifies Natural Earth 1:10m Admin 0 Map Units for detailed country assets, with optimized world geometry for broader context. Geometry preparation takes place outside the Flutter runtime.

MapLibre is a renderer; Natural Earth is a geographic data source; OpenStreetMap is a mapping-data ecosystem. They are not interchangeable dependencies.

The prototype used MapLibre's public demonstration style. That endpoint is not an approved production tile service. The original decision retained the possibility of OpenStreetMap-compatible base maps and replaceable providers, including self-hosted tiles, without making tile hosting an MVP requirement.

### Deterministic style initialization

The M0.7 prototype identified a rendering-order problem with declarative `MapLibreMap.layers` in the tested `maplibre` 0.3.6 iOS setup. Asynchronous layer registration could place polygon fills above markers and routes.

The adopted solution registers sources and layers sequentially through `StyleController`, awaiting operations and controlling layer placement where necessary. This approach was exercised on iOS and Web. It is a response to the observed package version and setup, not a general limitation of MapLibre.

Style replacement and asynchronous source updates must account for obsolete style instances. Reassess these assumptions when upgrading the mapping dependency.

## Evolution during M7

The implemented Map uses a theme-derived background style and bundled GeoJSON rather than a remote basemap. `TravelMap` defaults to `assets/geo/world_countries_complete.geojson`; the lightweight world asset remains available for overview rendering. Detailed country assets are addressed by ISO alpha-2 identifiers. No external tile provider is required for the core Map.

Map projections use existing repositories, without a dedicated Map API or persistent Map database. Geographic and completed-flight projections load independently. Aviation routes aggregate flights by unordered airport pair, reuse shared route geometry and split drawable lines at the antimeridian. They represent approximate geographic connections, not recorded aircraft trajectories.

M7.6 established independent layer visibility as presentation state. Normal layers and selected features have separate rendering inputs where needed, allowing contextual selections to remain visible when ordinary layers are hidden. The controls are page-scoped and do not persist changes to travel records.

M7.7 introduced progressive country, city and airport search results and SQLite FTS5 trigram acceleration for supported airport searches, retaining the existing SQL fallback. Search remains independent of MapLibre and does not change catalog identities or REST contracts.

The renderer uses style-generation checks and per-source synchronization to coordinate asynchronous updates. These mechanisms reduce stale updates but do not establish complete native-renderer correctness. The current behavior and remaining limitations are described in [Map](../features/map.md).

## Rationale and alternatives

MapLibre met the immediate interaction and rendering requirements on the tested platforms. Its style and source model provides control over layer ordering, selection and camera behavior while leaving geographic projections independently testable.

Bundled geometry makes country outlines available without a runtime boundary API or third-party tile requests. It also avoids introducing global tile infrastructure before a need for richer base maps has been demonstrated.

The development notes identify `flutter_map` as a fallback if the feasibility prototype failed. It was not adopted because the tested MapLibre implementation met the immediate Web and iOS requirements. Future self-hosted tiles were explicitly considered but deferred. The historical record does not establish a comprehensive comparison of mapping libraries or tile providers.

## Consequences

- Geographic presentation can evolve independently of personal record persistence and catalog identity.
- Local geometry requires asset preparation, packaging and performance management.
- Native style lifecycle and layer ordering require careful coordination and platform-specific regression testing.
- The current background-and-polygon map does not provide the detail of a street-level basemap.
- Local geographic assets do not imply offline access to personal history, offline editing or synchronization.
- A future external tile provider would introduce availability, attribution, licensing, caching and privacy obligations. Provider requests must not embed personal travel-history records; viewport-related privacy implications also require review.

Do not add a separate map database, global tile hosting or speculative clustering infrastructure without demonstrated requirements. Profile large travel histories before changing the projection or rendering strategy.

## Verification

The implementation is concentrated in `frontend/lib/features/map/`, with shared aviation geometry in `frontend/lib/features/flights/domain/flight_route_geometry.dart` and bundled geographic assets under `frontend/assets/geo/`.

Run the Map feature tests from the frontend directory:

```sh
flutter test test/features/map
```

Projection, geometry and widget tests complement rather than replace platform rendering checks. Before claiming full cross-platform support, validate style replacement, layer ordering, selection, camera framing and overlapping markers on iOS, Android and Web. The historical prototype did not validate Android, and comprehensive production renderer validation remains outstanding.

If a base-map provider is introduced, verify its actual terms, attribution, privacy implications and operational requirements before approving a production configuration.

## Related documentation

- [Architecture Overview](../architecture/overview.md)
- [Geographic Catalog Strategy](0003-geographic-catalog-strategy.md)
- [Map](../features/map.md)
- [Flights](../features/flights.md)
- [Privacy](../features/privacy.md)
- [Deployment Configuration](../deployment/configuration.md)
