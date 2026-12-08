# Geographic and aviation reference data

BeenAround uses local reference catalogs for destination searches, travel records, statistics and maps. These catalogs are shared across users; visits, residences, flights, wishlists and Trips remain private, user-owned records.

Reference identifiers, rather than names or map polygons, connect personal records to catalog entries. Updating a catalog must preserve those relationships. The normal travel-tracking experience does not require external geographic or aviation APIs.

## Sources and attribution

| Source | Dataset or purpose | License recorded by the project |
| --- | --- | --- |
| pycountry 26.2.16 | ISO 3166-1 country identifiers and names | LGPL-2.1-only (source library) |
| country_converter | Country-to-continent reference mapping | Requires verification |
| Natural Earth | 1:10m Admin 0 Map Units; 1:110m Admin 0 Countries | Public domain |
| GeoNames | cities1000 | CC BY 4.0 |
| OurAirports | Airport reference catalog | Public domain |
| AviationShop | Airline Codes | CC0 1.0 |
| TimezoneFinder | Offline airport time-zone resolution | Software and underlying data licenses require verification |

The application's [data attributions](../frontend/assets/legal/data_attributions.md) identify the geographic and aviation sources and describe the transformations applied to their data. MapLibre is the rendering technology, not the source of the geographic boundaries.

Upstream references:

- Natural Earth: <https://www.naturalearthdata.com/about/terms-of-use/>
- GeoNames: <https://www.geonames.org/>; [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- OurAirports: <https://ourairports.com/data/>
- AviationShop: <https://github.com/AviationShop/airline-codes>; [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

Preserve attribution and identify modifications when distributing derived GeoNames catalogs, including the mobile database. The project's MIT license does not replace third-party licenses. The license table records existing project declarations, not an independent verification of redistribution rights. Review the exact upstream releases and their terms before public distribution.

## Country catalog

The catalog contains 249 ISO 3166-1 countries and territories. Alpha-2 `code` is the canonical primary key; `alpha3_code` supports interoperability with other datasets. Names are display metadata, not identifiers.

The initial JSON snapshot was generated on 2026-10-21 using pycountry 26.2.16. It is stored in `backend/app/data/countries.json`. Migration `207072e16da8` seeds the database from an immutable migration snapshot rather than reading the current JSON at migration time.

To regenerate the source JSON, work from the backend directory in a development environment:

```bash
python -m pip install pycountry==26.2.16
python scripts/generate_country_catalog.py
```

This changes the JSON, not the database. Review changes and introduce a new versioned migration when the database reference catalog needs updating. Never rewrite historical migrations or remove identifiers referenced by personal records. pycountry is not required at application runtime.

See also the [country catalog notes](../backend/app/data/README.md).

## Continents and geographic counting

Migration `5d95bd4df642` provides the initial country-to-continent mapping. `scripts/generate_country_continents.py` reads the country JSON and the country_converter reference dataset through pandas. These generation dependencies must be available in the maintenance environment; their versions need to be recorded for reproducibility.

ISO catalog membership does not establish sovereignty. Geographic counting conventions (UN195, UN197 and all territories) and user-specific continent assignments are separate from catalog identity. A preference must not remove catalog entries or change another user's history.

The preferences and continent overrides are implemented, but their application across Explore, Map and Statistics is not yet complete. Do not interpret every displayed total as using the selected counting convention.

See [ADR 0007](decisions/0007-geographic-counting-and-continent-preferences.md) and [Preferences](features/preferences.md).

## Country geometry

Country geometry is separate from the country database catalog. Natural Earth identifiers do not always correspond directly to ISO codes. Explicit mapping, aggregation and validation are required, particularly for territories and multipart geometries.

| Asset under `frontend/assets/geo/` | Purpose | Observed size |
| --- | --- | ---: |
| `countries/{ISO2}.geojson` | Detailed individual country geometry (249 files) | 11 MB combined |
| `world_countries.geojson` | Lightweight world context | 420 KB |
| `world_countries_complete.geojson` | Complete world representation used by the main Map | 716 KB |
| `demo_countries.geojson` | Demonstration geometry | 100 KB |
| `cities_catalog.sqlite` | Native city reference catalog | 16 MB |

Sizes are development inventory observations, not release requirements. The lightweight and complete world assets serve different purposes and should not be substituted indiscriminately.

### Detailed geometry pipeline

The detailed source is Natural Earth 1:10m Admin 0 Map Units. Place the shapefile and required companion files under `backend/data/geography/source/`, with basename `ne_10m_admin_0_map_units`.

From the backend directory, with development dependencies installed:

```bash
python -m scripts.geography.inspect_dataset
python -m scripts.geography.inspect_geometry_mapping
python -m scripts.geography.validate_mapping
python -m scripts.geography.prepare_countries
python -m scripts.geography.optimize_geojson
python -m scripts.geography.split_countries
```

The preparation script uses `country_mapping.py` to resolve source features and produces `frontend/assets/geo/countries_detailed.geojson`. Optimization rounds coordinates to five decimal places and writes `countries_detailed_optimized.geojson`. Splitting produces individual ISO alpha-2 files in `countries/`.

Review missing codes, duplicate mappings, multipart geometry and interior rings. After successful validation, the two intermediate combined files can be removed. Check for obsolete output files rather than assuming regeneration cleans the directory.

### Lightweight world geometry

The separate world generator reads `frontend/assets/geo/source/ne_110m_admin_0_countries.shp` and its companion files. It uses the country JSON for identifier mapping.

From the backend directory:

```bash
python scripts/generate_world_geojson.py
```

The output is `frontend/assets/geo/world_countries.geojson`. Inspect unresolved source features and compare coverage and size against the previous asset.

The 1:110m source files exist locally but are not tracked in Git. The detailed source is also maintained outside the distributed runtime assets. Preserve the exact source releases or record how to retrieve them. The inspected generator writes only the lightweight world file; a reproducible generation procedure for `world_countries_complete.geojson` has not been established by the current documentation. Do not assume the detailed-country pipeline regenerates it.

## City catalog

GeoNames `cities1000` supplies populated-place reference data. GeoNames numeric IDs are canonical city identifiers. Country codes reference the country catalog; names, ASCII names, coordinates and population support display and search.

The prepared archive `backend/app/data/cities1000.csv.zip` is tracked in Git and used for database initialization. The large city catalog is not embedded in an Alembic migration.

### Preparing the archive

Obtain the intended GeoNames release and retain its original ZIP, containing `cities1000.txt`. Record the release or retrieval date and checksum.

From the backend directory (example local source path):

```bash
python -m scripts.geography.prepare_cities \
  --source data/geography/source/cities1000.zip \
  --countries app/data/countries.json \
  --output app/data/cities1000.csv.zip
```

The preparation script validates the 19-field source format, positive GeoNames IDs and duplicate identifiers. GeoNames uses `XK` for Kosovo, which is not present in the ISO catalog; this is an explicit compatibility consideration in the preparation code. Review the preparation report and unexpected country codes rather than silently accepting missing destinations.

Import into a migrated development database:

```bash
python -m scripts.geography.import_cities --catalog app/data/cities1000.csv.zip
```

The importer uses the configured database URL. Check the target before execution. Initialization and repeated imports must not be treated as a general-purpose catalog upgrade or synchronization mechanism.

### Native city catalog

Native Flutter clients use a bundled SQLite city catalog for local destination search. Web clients use the backend city API. The mobile catalog is generated from the same reference inputs so that selected IDs resolve on the server.

From the backend directory, using an illustrative catalog version (replace it with the actual recorded version):

```bash
python -m scripts.geography.build_mobile_catalog \
  --countries app/data/countries.json \
  --cities app/data/cities1000.csv.zip \
  --output ../frontend/assets/geo/cities_catalog.sqlite \
  --version 2026-12-05
```

The output SQLite file is tracked. Rebuild and validate it when city reference data changes. Test native and Web search against the same identifiers; a new mobile asset alone does not update an existing server database.

The backend supports paginated city search and batched ID resolution. The `scripts/geography/benchmark_city_search.py` utility can help assess search performance against a representative database.

## Airport catalog

OurAirports provides airport identifiers, names, municipalities, country information, coordinates, type and scheduled-service information. BeenAround retains the numeric source identifier and the OurAirports `ident`, with optional IATA and ICAO codes. Codes and names are not substitutes for stable record identity.

The normalized catalog includes the original source country code and resolved time-zone identifier. Airport search uses SQLite FTS5 with a trigram index where applicable, alongside literal matching and country or scheduled-service filters. The index is maintained through database triggers.

To import a local upstream CSV into a migrated maintenance database:

```bash
python -m scripts.aviation.import_airports --catalog data/catalogs/airports.csv
```

The importer validates and normalizes source records in a transaction. Review country mapping, identifiers, coordinates and time-zone coverage. An airport transit does not create a country visit.

### Airport time zones

Airport time zones are resolved offline using TimezoneFinder and stored as IANA time-zone identifiers. Flight timing uses those identifiers with local departure and arrival dates and times to derive elapsed duration. Missing, ambiguous or nonexistent local times must not be converted into invented durations.

Review time-zone changes separately from coordinate changes. The generation environment's TimezoneFinder version and time-zone data provenance should be recorded. See [Flights](features/flights.md) for timing rules.

## Airline catalog

The AviationShop Airline Codes dataset provides airline names, IATA and ICAO codes, callsigns and country names. The normalized catalog includes a numeric database ID and a source key using the `aviationshop:name:` namespace.

```bash
python -m scripts.aviation.import_airlines --catalog data/catalogs/airlines.csv
```

Run against a migrated maintenance database with the intended source CSV. The filename above is an example, not a required upstream filename.

Airline codes can be missing or shared. Do not assume that a code or a changed name uniquely identifies an existing airline. Preserve established IDs and source identities when planning updates. Personal data import resolves airline references across instances rather than assuming that local numeric IDs are globally interchangeable.

## Aviation snapshots

The normalized aviation catalogs can be exported independently of personal data. From the backend directory:

```bash
python -m scripts.aviation.export_catalogs \
  --database data/catalog-build.db \
  --output-dir data/catalogs
```

Use the actual maintenance database path in place of `data/catalog-build.db`. The exporter opens the source SQLite database read-only and reads both catalogs within one read transaction. It selects only reference fields, orders records by ID, normalizes the scheduled-service flag to a JSON boolean and rejects empty catalogs.

| Archive | JSON member |
| --- | --- |
| `airports.json.zip` | `airports.json` |
| `airlines.json.zip` | `airlines.json` |

JSON is compact UTF-8 with non-finite numbers rejected. ZIP member timestamps are fixed and each archive is written to a temporary file before replacement. The two replacements are not atomic as a pair; validate both outputs before publishing them together. Fixed timestamps aid reproducibility but do not guarantee identical compressed bytes across toolchain versions.

Snapshots are provisioned separately from the source repository. They are not personal exports or full database backups. Keep their source versions, checksums and generation environment with the release inventory.

## Initializing an instance

Run migrations before initializing reference catalogs. From the backend directory:

```bash
alembic upgrade head
python -m scripts.initialize_catalogs --aviation-catalog-dir data/catalogs
```

The initializer checks that countries exist, imports the packaged city archive when the city table is empty, then initializes the airport and airline tables from their respective snapshots when empty. The aviation directory defaults to `data/catalogs` or the `BEENAROUND_AVIATION_CATALOG_DIR` environment variable.

The snapshot importer validates the expected JSON members and record fields and preserves snapshot IDs. Existing nonempty aviation tables are skipped rather than replaced. Each catalog is initialized separately; successful earlier imports may remain committed if a later catalog fails.

A fresh installation with empty aviation tables requires both archives. Missing files cause initialization to fail. In Docker, the migration/initialization service must complete successfully before the API starts. This is a distribution prerequisite, not an optional flight-feature download.

See [Docker deployment](deployment/docker.md) and [Troubleshooting](deployment/troubleshooting.md) for operational procedures.

## Updating reference data

Catalog initialization is not an in-place upgrade strategy. Before changing an existing catalog:

1. Identify the upstream release, license, retrieval date and checksum. Record the generation tools and their versions.
2. Generate or import into a separate maintenance database or staging directory. Do not experiment against the live database.
3. Compare identifiers, coverage, changed names, coordinates, country assignments and removed entries with the previous release.
4. Determine whether existing references require a migration or explicit compatibility mapping. Preserve personal records and established identifiers.
5. Rebuild dependent assets, indexes or snapshots as required. Keep backend and native city catalogs compatible.
6. Run automated and visual validation. Back up the target instance before applying a reviewed update procedure.
7. Publish the compatible artifacts and attribution together. Review the diff and commit catalog changes separately from unrelated work.

Do not drop and recreate populated catalog tables to refresh reference data. A changed source identifier requires an explicit migration strategy. No general live catalog replacement workflow is established yet.

## Validation

From the backend directory:

```bash
ruff format --check scripts tests
ruff check scripts tests
python -m pytest -q tests/geography/ tests/aviation/
python -m pytest -q
```

From the frontend directory:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter test test/features/map/
flutter test
flutter analyze
```

Check catalog uniqueness, referential integrity, expected coverage, valid finite coordinates, search behavior, repeated initialization and failure handling. Validate fresh installation with both snapshots and with missing inputs. Compare asset sizes and confirm that generated GeoJSON can be parsed by the Flutter application.

For geometry changes, inspect representative countries on supported platforms:

| Country | Regression target |
| --- | --- |
| Spain | Continental geometry and neighboring context |
| Norway | Complex coastline and high latitudes |
| Cabo Verde | Island archipelago |
| Greece | Mainland and islands |
| Thailand | Elongated geographic extent |
| Maldives | Small islands and initial viewport |

Check initial bounds, selection, styling, panning, zooming and recentering. Include antimeridian and multipart geometries when testing world maps and flight routes. Small islands may be difficult to see at low zoom without being absent from the source data.

Prefer correcting a mapping or generation stage over editing individual generated GeoJSON files. Document any necessary country-specific correction in the pipeline.

## Repository and release considerations

The country JSON, prepared city archive, native city SQLite catalog and runtime GeoJSON assets are versioned. Raw world shapefiles and local aviation snapshots are not tracked. Keep intermediate artifacts, temporary inspection output, Python caches and personal databases out of Git.

Before committing a data change, review `git status --short`, `git diff --stat` and `git diff --check`. Inspect untracked files as well as tracked diffs. A source-data manifest with checksums and generation dependencies would make reconstruction more reliable without requiring every upstream archive to be committed.

### Outstanding maintenance work

| Item | Required follow-up |
| --- | --- |
| Aviation distribution | Establish a reliable way to provision both snapshots for a fresh public installation. |
| Complete world geometry | Document and validate its generation procedure. |
| Raw geographic sources | Record exact Natural Earth releases and retrieval instructions. |
| Provenance | Consolidate source versions, retrieval dates, checksums and generation dependencies. |
| Licensing | Verify redistribution terms for derived country data, continent data and time-zone data, as well as upstream attribution completeness. |
| Country catalog notes | Update `backend/app/data/README.md` to reflect implemented cities and geographic preferences. |
| Catalog upgrades | Define a tested compatibility and migration procedure before replacing populated reference catalogs. |

These are outstanding maintenance and release tasks, not implemented automation. Geographic and aviation data may be incomplete or outdated. Boundaries and classifications are intended for travel visualization, not assertions of sovereignty.

## Related documentation

- [Domain model](architecture/domain-model.md)
- [Database](architecture/database.md)
- [Geographic catalog strategy](decisions/0003-geographic-catalog-strategy.md)
- [Mapping technology](decisions/0006-mapping-technology.md)
- [Cities](features/cities.md), [Flights](features/flights.md) and [Map](features/map.md)
- [Personal data import](features/personal-data-import.md)
- [Backup and restore](deployment/backup-restore.md)
