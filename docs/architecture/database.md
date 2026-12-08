# Database architecture

BeenAround uses SQLite to store accounts, shared reference catalogs, personal travel history and application settings. SQLAlchemy 2 provides synchronous persistence and Alembic manages schema changes.

This document describes storage and integrity guarantees. Business rules belong in the [domain model](domain-model.md), and HTTP contracts in [API design](api-design.md).

## Database infrastructure

| Path | Responsibility |
| --- | --- |
| `app/core/config.py` | Database URL and deployment configuration |
| `app/db/base.py` | Declarative ORM base |
| `app/db/model_registry.py` | Registration of all 18 ORM models for complete metadata |
| `app/db/mixins.py` | Timestamps and portable identities |
| `app/db/session.py` | Engine and request sessions |
| `app/db/read_transactions.py` | Consistent SQLite reads |
| `app/db/write_transactions.py` | Coordinated SQLite writes |
| `app/db/diagnostics.py` | Database health and size diagnostics |
| `app/db/migration_diagnostics.py` | Revision inspection |
| `app/models/` | ORM schema declarations |
| `app/repositories/` | Queries and persistence operations |
| `migrations/` | Alembic environment and revision history |

### Engine and sessions

`create_database_engine()` creates a synchronous SQLAlchemy engine with `pool_pre_ping=True`. For file-backed SQLite databases, it creates the parent directory if necessary. In-memory databases do not require this step.

Each new SQLite connection executes:

```sql
PRAGMA foreign_keys=ON;
PRAGMA busy_timeout=5000;
```

Foreign-key enforcement is connection-specific. The busy timeout allows waiting for locks for up to five seconds; it does not guarantee that a write will succeed. The engine does not explicitly select WAL mode, synchronous mode or a custom pool.

The request session factory uses `autoflush=False` and `expire_on_commit=False`. `get_db()` yields a session and closes it afterwards, without committing automatically. Pending changes are not automatically flushed before queries. Loaded attributes remain available after commit, subject to normal ORM session-lifetime restrictions.

Connection liveness checks do not establish database integrity or migration compatibility. An asynchronous HTTP endpoint does not make the synchronous database driver asynchronous.

## Transaction boundaries

| Mechanism | Transaction behavior |
| --- | --- |
| `get_db()` | Request-scoped session; the operation owns commit and rollback |
| `sqlite_read_session(engine)` | Explicit `BEGIN`; rollback on exit |
| `sqlite_write_session(engine)` | `BEGIN IMMEDIATE`; flush and commit on success, rollback on failure |

Both explicit helpers require SQLite and bind a dedicated ORM session to an engine connection. They use the same autoflush and expiration settings as the request session factory.

### Consistent reads

`sqlite_read_session()` explicitly starts a transaction before application queries. This avoids relying on implicit SELECT transaction behavior in the SQLite driver's legacy transaction mode. Subsequent reads observe a consistent database snapshot. The helper rolls back the connection in a `finally` block and never commits changes itself.

The helper is intended for reads, not a database-enforced read-only connection. It does not reserve the writer lock in advance, but readers can still interact with writer locking depending on journal mode and transaction duration.

Personal export and import preview use consistent reads so that related records are not assembled from different committed states.

### Coordinated writes

SQLite permits one writer at a time. `sqlite_write_session()` executes `BEGIN IMMEDIATE` before application queries, allowing cooperating operations to check existing state under a reserved writer lock. After the caller returns, the helper flushes the session and commits the connection. Exceptions trigger rollback and propagate to the caller.

This is useful for residence overlap checks, visit association changes and transactional personal import. Account and session operations also have concurrency-sensitive checks; their exact transaction strategy belongs to the corresponding services.

A transaction should have one owner. Repositories must not commit intermediate changes in an operation that needs to be atomic. Writer reservation does not replace uniqueness constraints, ownership checks or error handling. Moving to another database would require revisiting these SQLite-specific strategies.

## Persisted entities

The model registry imports the following 18 models. Table definitions and migrations remain authoritative for individual columns.

| Model | Table | Role |
| --- | --- | --- |
| `User` | `users` | Account and ownership identity |
| `AuthSession` | `auth_sessions` | Persistent authentication sessions |
| `Country` | `countries` | Shared country catalog |
| `City` | `cities` | Shared city catalog |
| `Airport` | `airports` | Shared airport catalog |
| `Airline` | `airlines` | Shared airline catalog |
| `CountryVisit` | `country_visits` | Country visit history |
| `CityVisit` | `city_visits` | City visit history |
| `Residence` | `residences` | Completed residence periods |
| `Flight` | `flights` | Personal flights |
| `Trip` | `trips` | Travel organization |
| `TripCountryVisit` | `trip_country_visits` | Trip-country visit association |
| `TripCityVisit` | `trip_city_visits` | Trip-city visit association |
| `TripFlight` | `trip_flights` | Trip-flight association |
| `WishlistEntry` | `wishlist_entries` | Desired destinations |
| `UserPreferences` | `user_preferences` | Individual application preferences |
| `UserContinentOverride` | `user_continent_overrides` | Individual continent assignments |
| `InstanceSettings` | `instance_settings` | Installation-wide settings |

### Ownership and references

Personal records reference their owner through `user_id`. Shared catalog records are not owned by individual users. Foreign keys establish referential integrity, not authorization: a valid foreign key can still point to another user's record unless the service checks ownership.

Catalog identifiers must remain stable when updating data referenced by personal history. Across installations, portable import resolves catalog references rather than assuming all local identifiers are interchangeable.

### Internal and portable identities

The six personal record tables (`country_visits`, `city_visits`, `residences`, `flights`, `trips`, `wishlist_entries`) have internal UUID primary keys and non-null UUID `portable_id` columns. Each table has a unique constraint named `uq_<table>_user_portable_id` on `(user_id, portable_id)`.

`PortableIdentityMixin` defaults the portable identity to the original record ID when available in the insert context, otherwise to a new UUID. Import can explicitly supply the portable identity while assigning a new internal ID. Uniqueness is scoped to the owner and table, not to the entire installation.

Relationships continue to use internal keys. Portable export and import translate those relationships using portable identities. See [Personal data export](../features/personal-data-export.md) and [Personal data import](../features/personal-data-import.md).

`TimestampMixin` declares non-null `created_at` and `updated_at` fields using `DateTime(timezone=True)`, database defaults of `func.now()` and an SQLAlchemy update expression for `updated_at`. This declaration is not a database trigger or a guarantee that SQLite preserves timezone offsets.

### Association tables

| Table | Composite primary key | Reverse lookup index |
| --- | --- | --- |
| `trip_country_visits` | `trip_id`, `country_visit_id` | `ix_trip_country_visits_country_visit_id` |
| `trip_city_visits` | `trip_id`, `city_visit_id` | `ix_trip_city_visits_city_visit_id` |
| `trip_flights` | `trip_id`, `flight_id` | `ix_trip_flights_flight_id` |

Both foreign keys in each table use `ON DELETE CASCADE`. The composite key prevents duplicate links while permitting a record to belong to multiple Trips. There is no separate portable identity or owner column on these links. Ownership must be checked on both endpoints.

`city_visits.country_visit_id` is a separate nullable foreign key with `ON DELETE SET NULL` and an index for reverse lookup. It does not imply a Trip association.

## Dates and integrity constraints

### Visits, residences and Trips

Country and city visits require `started_on`, `ended_on` and their respective precision fields. Residences also require both boundaries, but only allow day or month precision. Trips allow either boundary to be absent.

Shared SQL expressions in `app/domain/visit_date_constraints.py` implement date/precision consistency:

- A missing date must have missing precision, where nullability permits it.
- Present dates require `day`, `month` or `year` precision.
- Month precision uses the first day of the month; year precision uses January 1.
- The earliest possible start must not exceed the latest possible end, calculated from the end precision.

`precision_check()` enforces canonical storage; `range_check()` validates chronological possibility; `optional_range_check()` permits missing Trip boundaries. Required column nullability and residence-specific precision checks provide additional restrictions.

These expressions do not enforce every domain rule. City-to-country visit containment, geographic consistency, residence overlap confirmation and stale confirmation handling require application validation. Overlapping residences are permitted; there is no exclusion constraint preventing them.

Trips additionally require a nonblank trimmed name.

### Flights

The flight model checks distinct departure and arrival airports, status in `flown` or `planned`, and optional cabin class in `economy`, `premium_economy`, `business` or `first`. A custom airline name must be nonblank if present and cannot coexist with a selected airline ID. An arrival time requires an arrival date.

Airport-local time interpretation and elapsed duration are application concerns, not guarantees of these CHECK constraints.

### Wishlist

`ck_wishlist_entries_exactly_one_destination` requires either `country_code` or `city_id`, never both or neither. Unique indexes on `(user_id, country_code)` and `(user_id, city_id)` prevent duplicate wishes of each type. SQLite permits multiple NULL values in unique indexes, so country and city entries can coexist.

These indexes are independent of portable identity uniqueness. The API's idempotent creation behavior still needs application logic.

### Shared catalogs

City coordinates have latitude and longitude bounds, and population must be nonnegative when present. Airport coordinates have corresponding bounds. Airline IATA and ICAO codes, when present, have length checks of two and three characters respectively. These checks do not establish global uniqueness of airline codes or guarantee the accuracy of source data.

## Accounts and configuration

`users` has unique indexes on username and email. Email and display name may be null. Password hashes and active/admin flags are persisted on the account. Session records reference the user and store hashed credentials; expiry, revocation and rotation are handled by authentication operations.

### User preferences

`user_preferences.user_id` is both primary key and foreign key, permitting at most one row per user. Deleting the user cascades to the preference row.

| Column | Allowed values | Default |
| --- | --- | --- |
| `appearance` | `dark`, `light`, `system` | `dark` |
| `language` | `en` | `en` |
| `distance_unit` | `km`, `mi` | `km` |
| `country_counting_system` | `un195`, `un197`, `all_territories` | `un195` |

The model uses non-native SQLAlchemy enums with CHECK constraints and application/database defaults. Persisting a preference does not mean every feature already applies it.

`user_continent_overrides` has composite primary key `(user_id, country_code)` and a non-null `continent` string. User deletion cascades; country deletion is restricted. Allowed country/continent combinations are enforced by application policy rather than an enumerated CHECK on this column.

### Instance settings

`instance_settings` uses integer primary key `id` with `CHECK (id = 1)` and no autoincrement. The migration creates the initial row. The schema prevents multiple rows but does not itself guarantee that the row cannot be deleted.

The instance name defaults to `BeenAround` and must have a trimmed length between 1 and 100. The optional description is limited to 500 characters. Public registration defaults to false and its stored value must be 0 or 1. These settings are independent of per-user preferences and environment-based deployment configuration.

## Indexes and query behavior

Selected explicit model indexes are listed below. This is not a complete physical index inventory; primary keys, column-level declarations and migration-created structures also matter.

| Table | Indexed columns |
| --- | --- |
| `users` | Username and email (separate unique indexes) |
| `cities` | Country and name |
| `airports` | Country and name; IATA; ICAO; municipality |
| `airlines` | Name; IATA; ICAO |
| `country_visits` | User and country |
| `city_visits` | User and city; linked country visit |
| `residences` | User and country; user and city |
| `flights` | User and departure date; user and status |
| `trips` | User and creation timestamp |
| `wishlist_entries` | User and country; user and city (unique) |

Owner-scoped queries must retain their authorization filters regardless of index selection. Indexes improve access paths but do not establish permissions. Evaluate query plans and representative data before adding indexes or caches.

### Airport FTS5 search

Revision `a40699dd94cf` introduces the external-content FTS5 trigram table `airports_fts`, indexing `iata_code`, `icao_code`, `ident`, `name` and `municipality`. Insert, update and delete triggers synchronize it with the authoritative airport table. The migration initially rebuilds the index; downgrade removes the search infrastructure rather than airport records.

The optimized search path uses candidate matching for supported ASCII alphanumeric queries of at least three characters, retaining relational filtering, ordering and pagination. Shorter or unsupported queries use the original SQL search path. Search equivalence should be preserved when changing this optimization.

## Alembic migrations

Alembic manages schema evolution separately from the FastAPI application factory. Docker deployment runs migrations and catalog initialization in a dedicated initialization service before starting the API. See [Docker deployment](../deployment/docker.md).

At the documentation revision of 2026-12-04, the repository has a linear chain of 31 revisions and one head, `c8f21e7b4a63`. The inspected local development database reports that same revision. Other installations must be checked independently.

Selected revisions:

| Revision | Change |
| --- | --- |
| `a88f2210d2e1` | Initial baseline |
| `ab7220a6eada` | Users |
| `5dc683645562` | Authentication sessions |
| `4bd62fcb5448` | Visit date precision |
| `585fa50a94a9` | Required complete visit ranges |
| `661eddca1403` | City-to-country visit association |
| `84549e88230a` | Historical residences |
| `e127e3a53525` | Global wishlist |
| `19378dcb50e0` | Trips |
| `d9aded7b280e` | Trip visit associations |
| `f0b236f889b4` | Personal flights |
| `704360cdf309` | Trip flight associations |
| `a40699dd94cf` | Airport trigram index |
| `9ad5d0b8f551` | Nullable display name |
| `cce104715acd` | User preferences |
| `6df0636124e7` | Country counting preference |
| `b708dc362b9d` | Continent overrides |
| `a779c6655743` | Instance settings |
| `c8f21e7b4a63` | Portable identities |

### Portable identity migration

The latest revision adds nullable portable UUID columns to all six personal tables, copies each existing internal ID into its portable ID, and verifies that no backfilled value is null or differs from the original ID. Alembic batch alterations then enforce non-nullability and owner-scoped uniqueness.

This preserves identities used by earlier version 1 exports without changing internal record IDs or association endpoints. Downgrade drops the unique constraints and portable columns in reverse table order. Although internal IDs survive, distinct imported portable identities are lost; downgrade followed by upgrade is not a lossless portability operation.

### Migration operations

From the backend directory, with the intended environment and database configured:

```bash
alembic heads
alembic current
alembic history --verbose
```

After reviewing pending changes and taking an appropriate backup:

```bash
alembic upgrade head
```

The online SQLite migration environment temporarily disables foreign-key enforcement for schema rebuilds, checks `PRAGMA foreign_key_check` after migrations and restores enforcement. Alembic reports non-transactional DDL for SQLite; do not assume a failed upgrade automatically restores the original schema.

Do not substitute `Base.metadata.create_all()` for migration testing against existing data. Do not use blind stamping or downgrades as recovery procedures. See [Updating](../deployment/updating.md).

## Deletion and referential integrity

| Parent removed | Foreign-key effect |
| --- | --- |
| User | Cascade to six personal record tables, sessions, preferences and continent overrides |
| Trip | Cascade to its association rows only |
| Country visit | Cascade to Trip links; set linked city visits' country visit reference to NULL |
| City visit | Cascade to its Trip links |
| Flight | Cascade to its Trip links |
| Referenced country, city, airport or airline | Restrict deletion where personal or catalog foreign keys reference it |

Deleting a residence or wishlist entry does not delete independent history. Deleting a Trip does not delete the records it organizes. Removing a link does not delete either endpoint.

Account deletion is an authorized application operation, not an unrestricted SQL delete. The service checks credentials, protects the last active administrator and checks cross-account relationship integrity before allowing cascades. Foreign keys alone cannot prevent cross-owner links. Shared catalogs and instance settings survive account deletion. See [Account management](../features/account-management.md) and [Privacy](../features/privacy.md).

## Catalog initialization

Country reference data is seeded through migrations. The Docker initialization service imports bundled cities and separately provisioned aviation snapshots when the respective catalogs are empty. Existing populated catalogs are not automatically replaced by this initialization path.

Snapshot import preserves catalog IDs and validates data before committing each catalog. Migration execution and catalog initialization are separate operations, not one atomic transaction. Reference data must remain distinct from personal export/import, which resolves existing catalog entries rather than creating new ones.

See [Geography data](../GEOGRAPHY_DATA.md) and [Docker deployment](../deployment/docker.md).

## Diagnostics and recovery

Database diagnostics check connectivity and report the database dialect and, where available, the size of the primary SQLite file. That size excludes auxiliary files such as WAL files. Migration diagnostics compare current database revisions with the available migration graph and expected heads; they distinguish up-to-date, behind, mismatch, unversioned and unknown states.

These read-only diagnostics are exposed through the administrative overview. They are not integrity checks, backup verification or automatic repair. The public health endpoint does not establish database readiness.

Docker stores the database under `/data/beenaround.db` using a persistent host mount. Local development uses its configured database URL. Backups must use a consistent SQLite backup mechanism or a properly stopped database, not an uncoordinated copy of a live primary file.

After restoring, verify integrity, foreign keys, revision compatibility, file permissions and application behavior. A database restore also restores historical account and session state. Personal JSON exports are not full instance backups. End-to-end restore and rollback validation remains outstanding.

See [Backup and restore](../deployment/backup-restore.md) and [Troubleshooting](../deployment/troubleshooting.md).

## Testing

The repository contains dedicated tests for database infrastructure, read transactions, migrations, portable identity migration, instance settings migration, country counting migration, airport FTS migration and database/migration diagnostics. Concurrency test modules cover visits, residences, wishlist entries, accounts, password changes, account deletion, registration, user creation, session management and instance settings. Catalog import and personal import parser tests are also present.

Persistence changes should verify:

- Fresh migration and upgrade of representative existing data, including backfills and foreign-key integrity.
- Canonical partial dates, nullability, unique constraints and association keys.
- Consistent read snapshots and rollback of failed multi-record writes.
- Concurrent check-then-write operations and stale confirmations.
- Non-destructive Trip deletion and correct account cascades.
- Portable identity preservation, owner-scoped uniqueness and import conflicts.
- Catalog search equivalence and FTS trigger synchronization.
- Multi-user authorization, including relationships that ordinary foreign keys cannot validate.

Test connections must enable foreign-key enforcement. Assert persisted state after failed writes, not just HTTP errors. The presence of a test module is not evidence that every scenario above is covered or that the current suite passes.

## Related documentation

- [Architecture overview](overview.md)
- [Domain model](domain-model.md)
- [Backend architecture](backend.md)
- [API design](api-design.md)
- [Authentication](authentication.md)
- [Security](security.md)
- [Testing](../development/testing.md)
- [Preferences](../features/preferences.md)
- [Administration](../features/administration.md)
- [Backup and restore](../deployment/backup-restore.md)

The planned physical entity-relationship diagram will use `docs/diagrams/structural/database-erd.drawio` with a corresponding SVG export. It will be prepared after the documentation review and before M11.
