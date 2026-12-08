# ADR-0003: Geographic Catalog Strategy

- **Status:** Accepted
- **Decision date:** Unknown (retrospective record)
- **Recorded:** 2026-11-22
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround needs stable geographic identities for visits, residences, wishlist destinations, maps and statistics. Place names are ambiguous and may change; geographic boundaries are not identifiers. Ordinary catalog lookup should not depend on an external geocoding service or require each user to maintain a separate copy of geographic data.

The initial country catalog was established in M1. M2.1–M2.3 introduced the city catalog and platform-specific lookup adapters. Map development subsequently added boundary assets without changing the persistent identity model.

## Decision

Use shared, locally managed geographic reference catalogs with stable identifiers, separate from personal travel records and rendering geometry.

### Country and city identity

| Catalog | Identity | Original source |
| --- | --- | --- |
| Country | ISO 3166-1 alpha-2 code; alpha-3 retained for interoperability | pycountry 26.2.16 |
| City | Integer GeoNames ID | GeoNames cities1000 |

The initial country snapshot contains 249 countries and territories and is stored in `backend/app/data/countries.json`. Alembic migration `207072e16da8` seeds an immutable initial snapshot. Runtime country lookup does not require pycountry or a live country API.

The recorded initial city import contains 171,514 cities across 245 country codes. These are historical dataset counts, not permanent coverage guarantees. City records reference the country catalog and retain names, ASCII names, coordinates, population and feature codes. Identical names do not imply identical cities.

ISO inclusion does not establish sovereignty. Geographic counting policies must remain separate from catalog membership; user preferences must not redefine catalog identity.

Catalog records are shared across users. Personal records reference them without copying them into user-owned catalogs. Catalog existence, search results and map selection do not establish visits, residences, wishlist membership or Trip associations. Authentication and ownership rules continue to apply to personal history.

### Cross-platform lookup

The shared Flutter `CityRepository` contract supports different access mechanisms:

| Platform | Adapter | Source |
| --- | --- | --- |
| Mobile | `LocalCityRepository` | Bundled, read-only SQLite city dataset |
| Web | `ApiCityRepository` | Authenticated backend catalog API |

Conditional imports select the platform adapter. `LazyCityRepository` defers initialization until needed and belongs to the authenticated application lifecycle. Catalog initialization should not block login or the primary Explore screen.

The backend supports text search, country filtering, browsing, pagination and ID resolution. Name matching prioritizes exact, prefix and substring matches, with population contributing to ordering. Selection retains catalog identity rather than relying on the displayed name. Adapter behavior should remain consistent at the contract level without requiring identical implementation details.

Local mobile lookup reduces server round trips; it does not make the entire application offline-capable. Personal record persistence still requires the backend.

### Geometry and aviation

Country boundaries are separate Natural Earth assets indexed by country code. The original detailed dataset uses 1:10m Admin 0 Map Units; the M1 milestone recorded 249 individual geometry assets and simplified world context. Rendering assets may evolve independently of catalog records. Geometry does not define sovereignty, visited status or persistent identity. See [ADR-0006](0006-mapping-technology.md) for rendering decisions.

Airport and airline catalogs extend the same separation of shared reference data from personal records. They use OurAirports and AviationShop respectively. Airport coordinates and country references support aviation visualization, not automatic geographic visits. These catalogs were introduced after the initial country and city decision.

### Catalog lifecycle

Catalog changes must be explicit, reproducible and validated. Preserve identifiers referenced by personal history, check uniqueness and geographic references, and coordinate changes with bundled mobile datasets. Do not silently modify the initial migration snapshot or replace populated catalogs during startup.

The current Docker initialization process seeds countries through migrations and imports cities and aviation catalogs when their tables are empty. Cities are packaged with the backend; normalized aviation snapshots are provisioned separately. Initialization is not an automatic catalog update mechanism. See [Docker deployment](../deployment/docker.md).

Personal export and import are distinct from catalog provisioning. Import resolves existing reference identities and checks compatibility rather than creating missing catalog records or assuming all local identifiers are interchangeable.

Dataset provenance, licensing, attribution and distribution obligations must be reviewed when sources or packaging change.

## Rationale and alternatives

Stable identifiers survive naming ambiguity and ordinary display-name changes. Shared catalogs avoid per-user duplication and support consistent relationships across features. Local data reduces external availability, privacy and rate-limit dependencies. Separating geometry allows map improvements without redefining historical records.

The following comparisons explain the trade-offs retrospectively; they are not a record of a formal alternatives vote.

| Approach | Trade-off |
| --- | --- |
| Match places by name | Simple initially, but ambiguous across countries, languages and renames. |
| Use live external geocoding for every lookup | Potentially broader coverage, but introduces availability, privacy, licensing and operational dependencies. |
| Copy locations into each user's history | Isolates records but duplicates reference data and complicates consistent search and statistics. |
| Treat map polygons as canonical country records | Couples persistent identity to changing boundary datasets. |
| Shared local catalogs with platform adapters (chosen) | Stable identities and reduced external dependencies, at the cost of dataset maintenance and version coordination. |

## Consequences

Catalog updates require compatibility checks and deliberate migration or import procedures. Bundled mobile data increases application footprint and can diverge from backend data if releases are not coordinated. GeoNames coverage is incomplete, and ISO and Natural Earth classifications may differ. Missing destinations must not be resolved by inventing identities or silently rewriting history.

A future geocoding fallback would require a separate design decision. Public distribution of aviation snapshots also remains subject to release and licensing work.

## Verification

Changes must preserve identifier uniqueness, country references, existing personal records, search ranking and pagination, adapter contracts, bundled catalog lifecycle and geometry-to-country mapping. Tests should distinguish same-name cities and verify that catalog operations do not create personal travel records. Catalog counts must not be confused with sovereignty or user-selected counting policies.

Physical-device installation and lookup behavior require platform-specific verification; the architecture alone does not establish successful operation on every device.

## Related documentation

- [ADR-0001 — Independent Travel Records](0001-independent-travel-records.md)
- [ADR-0006 — Mapping Technology](0006-mapping-technology.md)
- [Domain Model](../architecture/domain-model.md)
- [Database Architecture](../architecture/database.md)
- [Cities](../features/cities.md)
- [Countries](../features/countries.md)
- [Flights](../features/flights.md)
- [Map](../features/map.md)
- [Preferences](../features/preferences.md)
- [Personal Data Import](../features/personal-data-import.md)
- [Privacy](../features/privacy.md)
- [ADR Index](README.md)
