# ADR-0005: SQLite Persistence and Transaction Strategy

- **Status:** Accepted
- **Decision date:** Unknown (retrospective record)
- **Recorded:** 2026-11-22
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround needs relational storage for multiple users, shared reference catalogs and independent travel records. Ownership, referential integrity and atomic changes matter even in a small installation. The initial self-hosting target favors a database that does not require a separate service, its own credentials or an additional maintenance lifecycle.

SQLite fits that target, but permits only one writer at a time. Operations such as residence overlap validation and wishlist creation need to inspect existing records before writing. A concurrent change between validation and persistence can invalidate the original decision.

The development history records the selection of SQLite, SQLAlchemy 2 and Alembic, followed by the extraction of shared write coordination from Residence handling and its reuse in Wishlist services.

## Decision

Use SQLite as the initial server-side relational database, SQLAlchemy 2 for persistence and Alembic for explicit schema evolution. Coordinate race-sensitive writes through shared SQLite transaction infrastructure rather than reserving a writer lock for every request.

The backend owns the server database. Flutter accesses personal records through the REST API; its bundled city catalog is a separate reference-data store.

### Connection and transaction policy

Centralize engine and session configuration in `app/db/session.py`. Enable foreign keys on each SQLite connection and configure `busy_timeout=5000`. The timeout allows bounded waiting for locks; it does not guarantee successful writes.

Ordinary request sessions do not commit automatically. Operations that require read-before-write consistency use `sqlite_write_session(engine)` in `app/db/write_transactions.py`. The helper requires a SQLite engine, opens a dedicated connection and executes `BEGIN IMMEDIATE` before application queries. It binds an ORM session to that connection, flushes and commits on success, and rolls back on failure.

The transaction owner must encompass the complete invariant-sensitive operation. Repositories must not commit intermediate changes that belong to an atomic mutation. Keep writer reservations short and avoid external network calls while holding them.

This strategy coordinates competing writers at the database level. It does not establish that every service uses the same helper, nor does it replace ownership validation, foreign keys, uniqueness constraints or stale-state checks.

### Schema evolution

Apply reviewed Alembic migrations explicitly rather than automatically migrating during FastAPI startup. Test fresh installations and supported upgrades with representative existing records. Treat catalog initialization and schema evolution as separate operations unless a migration deliberately seeds or transforms reference data.

### Future database choice

Keep domain rules and REST contracts independent of engine-specific SQL where practical. Do not introduce a second database implementation or generic cross-database abstraction solely for hypothetical scaling. SQLite is the initial choice, not a permanent architectural constraint.

## Rationale and alternatives

SQLite avoids the operational overhead of a separate database server while providing relational constraints and transactions. SQLAlchemy and Alembic support a structured persistence layer and repeatable schema evolution. Targeted `BEGIN IMMEDIATE` transactions make writer reservation explicit before sensitive checks without imposing that policy on read-only requests.

The original history does not establish a formal comparative benchmark. The following alternatives describe the trade-offs retrospectively.

| Approach | Advantage | Trade-off |
| --- | --- | --- |
| PostgreSQL from the outset | Greater write concurrency and server-side operational capabilities | Additional service and maintenance before demonstrated need |
| Ordinary read-then-write sessions everywhere | Less explicit transaction machinery | Sensitive validations can race with concurrent changes |
| `BEGIN IMMEDIATE` for every request | Uniform transaction opening | Unnecessary writer reservation for reads |
| Feature-specific locking helpers | Locally tailored coordination | Duplicated infrastructure and inconsistent transaction behavior |

## Subsequent implementation

The accepted decision remains in effect. Later development extended its application without changing the storage engine:

- Visit changes, Trip associations and other invariant-sensitive mutations reuse coordinated write transactions. Account and session services also use conditional writes where required by their concurrency rules.
- Airport search uses an SQLite FTS5 trigram index with synchronization triggers. This is a persistence optimization, not a change to the domain model.
- M9 introduced `sqlite_read_session(engine)` for consistent personal export and import preview snapshots. It explicitly starts a transaction with `BEGIN` and rolls back on exit. It is not a database-enforced read-only connection.
- Personal import revalidates the preview and applies accepted changes in one coordinated write transaction. Portable identities are protected by owner-scoped uniqueness constraints.
- M10 introduced a Docker initialization service that applies migrations and initializes catalogs before the API starts. The deployed database is persisted under `/data/beenaround.db`; the initial API configuration uses one worker.

See [Database architecture](../architecture/database.md) for current transaction mechanics, schema, migration history and diagnostics.

## Consequences

The installation remains small and relational integrity is enforced centrally. The application still needs explicit transaction ownership, authorization checks and regression tests for concurrent mutations.

SQLite's single-writer model can cause lock waits and failures under contention. Long imports or other large transactions may delay competing writes. SQLAlchemy does not eliminate these limitations, and the SQLite-specific helpers would need replacement or redesign for another database engine. FTS5 search and SQLite-specific migration behavior would also require review.

SQLite migrations can involve table rebuilds and non-transactional DDL. A failed migration must not be assumed to restore the previous schema automatically. Operators need consistent backups and a verified recovery procedure before upgrades.

## Operational boundaries and reconsideration

The engine does not explicitly configure WAL mode. Verify the journal mode of an actual installation before making operational assumptions. WAL evaluation remains separate from the accepted persistence decision.

Docker persistence has been introduced, but end-to-end backup restoration and rollback validation remain outstanding. Use a SQLite-aware backup mechanism or a properly stopped database. Personal JSON exports are not full instance backups; restoring the database also restores historical account and session state.

Reconsider the storage engine when measured lock contention, sustained write workloads, recovery requirements or a need for multiple API replicas justify the operational cost of a database server. No numeric migration threshold has been accepted. A shared SQLite file is not a distributed database architecture.

## Verification

Regression coverage should establish foreign-key enforcement, migration compatibility, atomic rollback, consistent read snapshots, concurrent invariant checks, stale-confirmation handling and owner-scoped integrity. Lock failures must not leave partial changes. Backup restoration must be validated independently of migration and service tests.

The repository contains database, migration and concurrency test modules. Their presence does not establish that every transaction boundary or operational recovery scenario has been verified.

## Related documentation

- [Database architecture](../architecture/database.md)
- [Backend architecture](../architecture/backend.md)
- [Domain model](../architecture/domain-model.md)
- [Testing](../development/testing.md)
- [Docker deployment](../deployment/docker.md)
- [Backup and restore](../deployment/backup-restore.md)
- [Updating](../deployment/updating.md)
- [ADR-0001: Independent Travel Records](0001-independent-travel-records.md)
