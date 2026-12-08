# ADR-0010: Source-Based Docker Distribution

- **Status:** Accepted
- **Decision date:** M10 (exact date unknown)
- **Recorded:** 2026-12-05 (retrospective record)
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround needs a deployment model that allows an operator to run the application on a private server without installing and maintaining separate Python and Flutter development environments on that host. Application updates must preserve personal travel history, instance settings and reference catalogs.

M10 established the first operational self-hosted deployment. Public repository publication, automated releases and native application distribution were deliberately left to subsequent milestones. The distribution model therefore needs to work without a public container registry.

## Decision

Build the backend and Flutter Web images from a selected source revision and orchestrate them with Docker Compose. Keep application artifacts replaceable and persistent data under the operator's control.

The initial distribution is source-based. Application images are built locally rather than obtained from a published application registry. Build dependencies may still require Internet access; source-based distribution does not imply an offline or fully reproducible build.

### Service boundaries

Use three services with two application images:

| Service | Responsibility |
| --- | --- |
| `beenaround-migrate` | Apply Alembic migrations and initialize reference catalogs, then exit. |
| `beenaround-api` | Serve the authenticated REST API using the initialized database. |
| `beenaround-web` | Serve compiled Flutter Web assets and proxy API requests. |

The migration and API services share the backend image, keeping schema tooling and application code aligned with the selected revision. The API starts after successful initialization; the Web service starts after the API health check succeeds.

These dependencies establish startup order, not a continuous readiness guarantee. Schema changes must not run concurrently with application writes during an upgrade.

Use multi-stage builds to separate compilation and dependency installation from runtime. The backend runs as a dedicated non-root user with one Uvicorn worker, consistent with the initial SQLite deployment strategy in [ADR-0005](0005-sqlite-persistence.md). The Web runtime contains compiled assets and Nginx rather than the Flutter SDK.

### Same-origin access

Publish the Web service rather than the API. Nginx serves the application and forwards `/api/` requests over the internal Docker network. Flutter Web derives the API origin from the browser origin in release builds, so an instance-specific API address does not require recompilation.

Serve the MapLibre JavaScript and stylesheet locally, and compile Flutter Web without relying on its web resources CDN. This reduces third-party runtime dependencies without implying that every application operation is available offline.

Keep the default host binding on loopback. Remote access requires an intentional network configuration. Production HTTPS termination belongs to the operator's reverse proxy; the bundled Nginx configuration does not terminate TLS.

### Configuration and persistence

Keep deployment configuration in operator-managed environment variables and instance settings in the database. Validate production configuration at startup, including the authentication secret, HTTPS origins and disabled debug mode.

Mount persistent local storage at `/data` for both backend services. Container replacement must not replace the database. Preserve the environment file and authentication secret across ordinary updates. Personal databases and private environment files are excluded from application build contexts.

Treat database backup and restore as instance-level operations, distinct from personal data portability in [ADR-0008](0008-portable-personal-data-and-stable-record-identities.md).

### Reference catalog initialization

Keep shared reference catalogs separate from personal history. Country seed migrations establish the country catalog; the initializer checks its presence and initializes empty city, airport and airline tables.

Package the city import resource with the backend. Supply normalized aviation snapshots separately through a read-only `/catalogs` mount. Do not require a copy of an existing personal database to provision aviation reference data.

Initialization preserves populated catalogs. Each city or aviation catalog has its own write transaction, so successful initialization of one catalog may survive a later catalog failure. Repeated startup is not a catalog synchronization or repair mechanism.

A fresh installation requires compatible aviation snapshots. The current workflow can generate these from an existing populated reference database, but does not automatically download them. Public snapshot provisioning and distribution rights remain release concerns.

## Alternatives

The following are retrospective comparisons, not a record of formally evaluated historical proposals.

| Alternative | Trade-off |
| --- | --- |
| Install Python, Flutter and Nginx directly on the host | Avoids containers but transfers dependency management and runtime configuration to each operator. |
| Publish prebuilt application images | Simplifies installation and avoids local compilation, but requires a release pipeline, registry and supported architecture policy. |
| Run migrations inside API startup | Reduces service count but couples schema changes and catalog initialization to application startup and complicates failure handling. |
| Publish the API separately from the Web application | Allows independent hosting but introduces additional origin, cookie and deployment configuration concerns. |

Prebuilt images remain a compatible future distribution option. Adopting them would not require abandoning the service boundaries or persistence model.

## Consequences

Operators can deploy from a known source revision without a public application registry or host development toolchain. The same backend image supplies the migration and API runtime, and the same Web build can serve different instances.

Local builds consume host resources and depend on access to build dependencies. Version tags alone do not guarantee identical artifacts or identify every source change. Operators must retain the intended source revision, configuration and a consistent database backup when updating.

A failed initialization prevents normal fresh startup, but neither a failed migration nor reverting an image guarantees restoration of the previous database schema. Recovery requires a tested backup and restore procedure.

## Implementation and validation

M10 recorded successful ARM64 and AMD64 builds, fresh database initialization, repeated catalog initialization, preservation of existing catalogs, persistent storage permission checks, an existing database migration rehearsal and a private AMD64 deployment using revision `a290085`. The deployment was accessible through the local network and Tailscale.

The current distribution is manually operated. Git-based update rehearsal, complete rollback rehearsal, native deployment validation, public catalog distribution and public security review remain outstanding. The static API health endpoint does not verify database writability or catalog completeness.

Private deployment success does not establish readiness for unrestricted Internet exposure. Automated image publication, stronger build reproducibility and operational readiness checks can be introduced when release requirements justify them.

## Related documentation

- [Docker Deployment](../deployment/docker.md)
- [Configuration](../deployment/configuration.md)
- [Updating](../deployment/updating.md)
- [Backup and Restore](../deployment/backup-restore.md)
- [Troubleshooting](../deployment/troubleshooting.md)
- [ADR-0003: Geographic Catalog Strategy](0003-geographic-catalog-strategy.md)
- [ADR-0004: Authentication and Sessions](0004-authentication-and-sessions.md)
