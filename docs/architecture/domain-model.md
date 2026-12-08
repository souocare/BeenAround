# Domain model

BeenAround stores a user's travel history as separate records for visits, residences and flights. Trips organize those records, while the global wishlist records places the user would like to visit. Explore, Map and Statistics read the same underlying history rather than maintaining their own copies.

This document describes entities, relationships, ownership and business rules. For table definitions and constraints, see [Database](database.md). For HTTP request and response formats, see [API design](api-design.md).

## 1. Entity groups

| Group | Entities | Purpose |
| --- | --- | --- |
| Identity | `User`, `AuthSession` | Accounts and authentication sessions |
| Geography | `Country`, `City` | Shared destination catalog |
| Visits | `CountryVisit`, `CityVisit` | Individual visits to countries and cities |
| Residence history | `Residence` | Completed periods of living in a place |
| Aviation | `Airport`, `Airline`, `Flight` | Shared aviation catalog and personal flight records |
| Trips | `Trip`, `TripCountryVisit`, `TripCityVisit`, `TripFlight` | Organize existing visits and flights |
| Wishlist | `WishlistEntry` | Countries and cities the user wants to visit |
| Preferences and configuration | `UserPreferences`, `UserContinentOverride`, `InstanceSettings` | Personal preferences and installation-wide policy |

The backend stores these concepts in separate SQLAlchemy model modules under `app/models/`. The domain modules under `app/domain/` contain reusable rules for dates, associations, residences, flights and distances.

## 2. Ownership and shared catalogs

### Users and sessions

Personal travel records belong to a user. The backend derives the user from the authenticated request; clients do not choose an arbitrary record owner. A request involving two personal records must authorize access to both.

This applies to direct reads and writes, Trip associations and derived information such as map data or statistics. Shared Trips and broader social access are future features, not exceptions to the current privacy model.

`AuthSession` belongs to the authentication model rather than travel history. Its lifecycle is described in [Authentication](authentication.md).

### Record identity

The six personal record types (`CountryVisit`, `CityVisit`, `Residence`, `Flight`, `Trip` and `WishlistEntry`) each have an internal identifier and a non-null UUID `portable_id`. The internal identifier addresses a record within an installation; the portable identifier preserves its identity across exports and imports. Uniqueness is scoped to the owner and record type, not to all records across all accounts.

Portable identity does not confer access to a record or identify its owner. Import resolves relationships within the receiving account and assigns new internal identifiers to newly imported records. Trip associations refer to existing records rather than carrying independent portable identities.

### Countries and cities

`Country` and `City` are shared reference records. A country can contain many catalog cities, and different users can refer to the same destination without sharing their travel histories.

A catalog relationship does not establish a visit. For example, the fact that a City belongs to a Country does not mean a particular user has visited either one.

### Airports and airlines

`Airport` and `Airline` are also shared catalogs. Flights reference airports and can include airline information. Looking up an airport, flying through it or using it as a connection must not create a visit to the surrounding country or city.

## 3. Country and city visits

`CountryVisit` and `CityVisit` each represent one historical occurrence. A user can record multiple visits to the same country or city. The catalog destination and the user's visits to it are different entities.

Visits do not need to belong to a Trip. Their identity and lifecycle remain independent of any later organization.

### Required dates and precision

Country and city visits require both ends of a date range. Each boundary also carries its precision:

| Field | Required | Meaning |
| --- | --- | --- |
| `started_on` | Yes | Stored start boundary |
| `started_on_precision` | Yes | `day`, `month` or `year` |
| `ended_on` | Yes | Stored end boundary |
| `ended_on_precision` | Yes | `day`, `month` or `year` |

A month or year is partial knowledge, not an assertion that a visit began or ended on a particular day. Storage normalization must preserve the distinction between canonical values and dates the user actually knows.

Validation considers the possible calendar intervals represented by each precision. An invalid or impossible ordering must be rejected. Omitting a field in a partial update does not mean clearing it; clearing a required date is not supported.

The date behavior is implemented around `app/domain/visit_dates.py` and `app/domain/visit_date_constraints.py`.

### Linking a city visit to a country visit

A `CityVisit` may be explicitly associated with a `CountryVisit` in the same country. A city visit may also exist without that association, and a country visit can cover several city visits.

The rules are:

1. Both visits belong to the authenticated user.
2. The country visit refers to the country identified by the city's catalog entry.
3. The city visit's possible date range must fit within the country visit's range, or the user must approve a proposed expansion.
4. Expansion cannot happen silently. Confirmation must refer to the current proposed change; stale confirmations are rejected.
5. Creating a city visit together with a requested country visit is an atomic operation.
6. Omitting an association field in a PATCH keeps the existing link. Explicit removal is a separate choice.
7. Deleting a country visit does not delete its associated city visits.

This relationship is separate from any Trip association. Registering a city must not silently create a country visit.

The related rules live in `app/domain/city_country_visit_association.py` and `app/services/city_country_visit_creation.py`; date expansion also has a dedicated service.

## 4. Residences

`Residence` records a completed period during which a user lived in a country or city. It is not a visit and does not create a `CountryVisit` or `CityVisit`.

A residence can identify a country and, where applicable, a city in that country. Multiple residence periods in the same place are allowed.

Current residence rules require a start and end boundary with `day` or `month` precision. Year-only dates and open-ended current residences are outside the implemented model described here.

### Overlapping periods

Residence periods may overlap, but creating or editing an overlapping period requires explicit confirmation. Partial dates can make an overlap certain or merely possible; both cases need appropriate handling.

The backend must reject confirmations whose assumptions are no longer current. It must not silently change residence dates to avoid an overlap. Operations that check and update related records need an atomic transaction.

A city residence can contribute to a derived country-level *Lived* indicator without creating a second residence record.

## 5. Flights

A `Flight` is a personal record of a journey between departure and arrival airports. It exists without visits, residences or Trips.

The flight model includes a required departure calendar date and status. Other information can include the airline, flight number, local departure and arrival times, arrival date, aircraft details, seat, cabin class and notes, subject to the applicable API contract.

### Flight time

Flight creation uses an exact departure date in `YYYY-MM-DD` format. The earlier idea of partial flight dates is not part of this contract.

Departure and arrival clock times belong to their respective airports' local timezones, not the timezone of the device recording the flight. Elapsed duration, when calculable, must use timezone-aware instants rather than subtracting displayed local times.

The status distinguishes `flown` from `planned`. Statistics for completed flights use the recorded status instead of treating all past-dated flights as completed.

### No implicit visits

Creating a Flight, even one involving an airport connection, never marks a country or city as visited. Removing a Flight from a Trip only removes the link. Deleting a Trip preserves its Flights.

Relevant backend modules include `app/domain/flights.py`, `app/services/flights.py` and `app/services/flight_time.py`.

## 6. Trips

`Trip` is an organizational record with a name and optional descriptive and date information. Its dates, when supplied, are distinct from the dates of the visits and flights it contains. Linking or unlinking a record must not silently change Trip dates.

Trip associations are represented by three separate entities:

| Entity | Relationship |
| --- | --- |
| `TripCountryVisit` | Trip to CountryVisit |
| `TripCityVisit` | Trip to CityVisit |
| `TripFlight` | Trip to Flight |

Each represents a many-to-many relationship: a Trip can contain several records, and one visit or flight can be associated with more than one Trip.

The following rules apply:

- Every association requires an explicit user action. Date compatibility can produce a suggestion, not a saved link.
- The backend checks ownership of both sides before an association is changed.
- Linking a city visit does not automatically link its country visit, or vice versa.
- Removing an association preserves the original record.
- Deleting a Trip removes its associations but does not delete its visits or flights.
- Sharing a record between Trips must not duplicate the underlying record.

Trips can be created from the Trips feature. Creating a Trip directly during visit registration remains a planned shortcut.

Trip dates may be absent and can carry partial-date precision. Do not infer a persisted Trip status machine from the presence of date fields alone.

See [Trips](../features/trips.md) and [Trip associations](../features/trip-associations.md).

## 7. Global wishlist

`WishlistEntry` marks a country or city the user wants to visit. It is independent of visits, residences, flights and Trips.

An entry refers to exactly one destination: either a country through `country_code`, or a city through `city_id`.

A city wishlist entry does not automatically create a country wishlist entry, even though the city has a catalog country. Users can choose to add both destinations explicitly.

The global wishlist has these rules:

- One entry per user and destination; repeated additions should not produce duplicates.
- Entries have no start or end travel date.
- Adding an entry does not create a visit or residence.
- Recording a visit does not automatically remove the matching wishlist entry.
- Trip-specific planned destinations are a separate, future concern.

A destination may simultaneously appear as *Been*, *Lived* and *Wish*. These are different dimensions, not mutually exclusive states.

## 8. Preferences and geographic classification

`UserPreferences` stores at most one preference record per user, keyed by `user_id`. Effective defaults apply when a stored preference record is absent.

| Preference | Supported values | Default |
| --- | --- | --- |
| Appearance | `dark`, `light`, `system` | `dark` |
| Language | `en` | `en` |
| Distance unit | `km`, `mi` | `km` |
| Country counting system | `un195`, `un197`, `all_territories` | `un195` |

The counting conventions express how a user wants geographic coverage to be presented. They do not change catalog identity or delete visits to destinations outside a selected convention. English is currently the only supported language value.

`UserContinentOverride` stores an alternative continent assignment for a particular user and country. Its identity is the pair (`user_id`, `country_code`), so each user can have at most one override per country. The application policy restricts which alternatives are available:

| Countries | Allowed continents |
| --- | --- |
| Armenia, Azerbaijan, Cyprus, Georgia, Kazakhstan, Russia, Türkiye | Asia, Europe |
| Egypt | Africa, Asia |

Selecting the catalog default removes the override. Neither changing a counting convention nor assigning a different continent changes the shared catalog or another user's preferences.

Preference persistence and management are implemented. Applying geographic counting, continent overrides and distance units consistently across Explore, Map and Statistics remains incomplete. The stored preference is not evidence that every derived view already honors it. See [Preferences](../features/preferences.md).

## 9. Instance settings and account lifecycle

`InstanceSettings` represents installation-wide configuration, not a user's preferences. Alembic creates the initial singleton record with ID `1`. The database prevents additional singleton identities; the application expects the record to exist.

| Setting | Meaning | Default |
| --- | --- | --- |
| `instance_name` | Non-blank name, up to 100 characters | BeenAround |
| `instance_description` | Optional description, up to 500 characters | None |
| `allow_public_registration` | Whether public account registration is permitted | False |

These settings are distinct from deployment configuration such as secrets, database paths and trusted origins.

A `User` has a UUID identity, unique username, optional unique email, optional display name, password hash, and independent active and administrator flags. Accounts are active and non-administrative by default. First-run setup establishes the initial administrator. Subsequent public registration requires completed setup and an enabled registration policy; it does not automatically establish a session.

Deactivation prevents access without deleting travel history. Administrative password resets and deactivation revoke the affected account's sessions. Administrative operations and account deletion must preserve at least one active administrator. Administrators do not gain general access to other users' travel histories merely by holding that role.

Account deletion requires the authenticated user's current password and removes the account, sessions, preferences, overrides, personal records and their associations. Cross-account relationship inconsistencies block deletion rather than allowing unintended changes to another account. Shared catalogs and instance settings remain intact. Existing backups and previously exported files are outside this deletion boundary.

See [Account management](../features/account-management.md), [Administration](../features/administration.md) and [Privacy](../features/privacy.md).

## 10. Personal data portability

Personal export represents the user's six record types, their relationships, the reference data needed to resolve them, and effective preferences and continent overrides. It excludes credentials, sessions, other accounts and instance settings. It is not a full installation backup.

Import uses portable identities to distinguish existing equivalent records from new records and conflicting versions. An equivalent record is left unchanged; an incompatible record with the same portable identity blocks the import rather than being silently overwritten. Wishlist entries also have a natural destination uniqueness rule. Catalog references must resolve against existing shared catalogs; import does not create catalog entries.

Relationships are reconstructed using resolved records in the receiving account. Existing Trip associations are preserved and missing associations can be added. Preferences are imported only when requested. Residence overlaps with existing records can block import; overlaps within the source history are reported as warnings.

Preview describes the proposed changes without persisting them. Confirmation rechecks the relevant state and rejects stale or blocked previews. The confirmed import is atomic. See [Personal data export](../features/personal-data-export.md) and [Personal data import](../features/personal-data-import.md) for the format and detailed conflict rules.

## 11. Lifecycle boundaries

The relationships above define which changes must remain independent.

| Action | Must not happen automatically |
| --- | --- |
| Register a CityVisit | Create a CountryVisit or expand its dates without the user's decision |
| Register a Residence | Create a country or city visit |
| Add a WishlistEntry | Mark a destination as visited or lived in |
| Register a Flight | Mark airport countries or cities as visited |
| Associate a record with a Trip | Associate related country or city records |
| Remove a Trip association | Delete the underlying record |
| Delete a Trip | Delete its visits or flights |
| Register a visit to a wishlist destination | Remove its wishlist entry |
| View Map or Statistics | Write new historical records |

ORM relationships and database cascades must preserve these rules. The exact foreign-key actions and uniqueness constraints are specified by the SQLAlchemy models and Alembic migrations, not by the conceptual diagram alone.

## 12. Dates, transactions and consistency

Partial dates represent possible calendar intervals. This matters both for validation and for decisions based on temporal overlap, including city-to-country visit associations, residence overlaps and Trip suggestions.

Where an operation reads existing records to decide whether a write is permitted, the consistency check and write must use an appropriate transaction.

The backend provides `sqlite_write_session()` in `app/db/write_transactions.py`. For SQLite, it starts a transaction using `BEGIN IMMEDIATE` before application reads, flushes changes, commits on success and rolls back on errors. This is a tool for write paths that require a stable pre-write check; its existence does not imply every write uses it.

User confirmations tied to a particular state must be rejected when that state changes before the confirmed operation is applied. Export and import preview use consistent read transactions; confirmed import reserves the SQLite write transaction before rechecking the preview and applying changes.

## 13. Derived views

Explore, Map and Statistics read the underlying records for different purposes:

- Explore exposes the travel history and the actions used to manage it.
- Map turns locations and flights into geographic layers, route lines and selections.
- Statistics aggregates records according to explicit counting rules.

Derived views do not become additional authoritative travel events. For example, associating a single Flight with two Trips does not make it two completed flights. A residence may contribute to country coverage without becoming a CountryVisit.

Geographic milestones use explicit visits and their possible start-date intervals. For a destination with several visits, the earliest possible first visit is the minimum lower bound, and the latest possible first visit is the minimum upper bound. The first destination is known only when its latest possible first visit precedes every other destination's earliest possible first visit. The latest newly discovered destination uses the reverse comparison of first-visit intervals, not the most recent repeat visit. Overlapping or tied intervals produce an ambiguous result; no candidates produce an unavailable result. A single candidate is known even if its date is partial.

Each statistic must state whether it counts explicit visits, residences, completed flights, unique destinations or some combination. See [Statistics](../features/statistics.md).

## 14. Domain code and tests

The backend separates reusable rules into domain modules, including:

| Module | Concern |
| --- | --- |
| `visit_dates.py` | Date precision and interval handling |
| `visit_date_constraints.py` | Visit date validation |
| `city_country_visit_association.py` | City-to-country visit rules |
| `residences.py` | Residence validation and overlaps |
| `flights.py` | Flight rules |
| `trip_dates.py` | Trip date rules |
| `geographic_distance.py` | Geographic distance calculations |
| `geographic_milestones.py` | Precision-aware first and latest new destination milestones |

API routes handle HTTP input and output, services coordinate operations, and repositories access persisted records. Rules that must hold across entry points belong in the backend rather than being reimplemented in Flutter forms.

Tests for this model should cover independent repeat visits; partial-date ranges; explicit and geographically valid city/country links; stale confirmations; residence overlaps; flight status and timezone behavior; non-destructive Trip associations; wishlist uniqueness; and ownership checks across users. Map and Statistics must not modify the records they display. Regression coverage should also address portable identity scope, import equivalence and conflicts, stale previews, preference isolation, last-active-administrator protection and account deletion without damage to shared catalogs or other accounts.

## Related documentation

- [Architecture overview](overview.md)
- [Backend architecture](backend.md)
- [Frontend architecture](frontend.md)
- [Database](database.md)
- [API design](api-design.md)
- [Security](security.md)
- [Countries](../features/countries.md)
- [Cities](../features/cities.md)
- [Residences](../features/residences.md)
- [Flights](../features/flights.md)
- [Trips](../features/trips.md)
- [Trip associations](../features/trip-associations.md)
- [Wishlist](../features/wishlist.md)
- [Statistics](../features/statistics.md)
- [Preferences](../features/preferences.md)
- [Account management](../features/account-management.md)
- [Administration](../features/administration.md)
- [Personal data export](../features/personal-data-export.md)
- [Personal data import](../features/personal-data-import.md)

A structural UML class diagram is planned at `docs/diagrams/structural/domain-model.drawio`, with an SVG export under `docs/diagrams/exports/structural/`. The diagram will be created during the documentation consolidation phase, before M11.
