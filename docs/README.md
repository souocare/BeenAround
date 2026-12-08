# BeenAround documentation

BeenAround is a self-hosted, multi-user application for recording and exploring personal travel history. The [repository README](../README.md) introduces the project; this directory explains its architecture, features, development workflow, and operation.

The documentation covers the implementation through M10. Remaining limitations and planned improvements are described in the relevant guides. An implemented feature does not necessarily have automated coverage on every supported platform.

## Where to start

| If you want to… | Start here |
| --- | --- |
| Understand the system | [Architecture overview](architecture/overview.md) and [Domain model](architecture/domain-model.md) |
| Run the application locally | [Getting started](development/getting-started.md) |
| Host your own instance | [Docker deployment](deployment/docker.md) and [Configuration](deployment/configuration.md) |
| Understand a feature | [Feature documentation](#features) |
| Contribute a change | [Contributing](development/contributing.md), [Conventions](development/conventions.md), and [Testing](development/testing.md) |
| Understand a design decision | [Architecture decision records](decisions/README.md) |

## Architecture

| Document | Covers |
| --- | --- |
| [Overview](architecture/overview.md) | System components, responsibilities, and boundaries |
| [Domain model](architecture/domain-model.md) | Travel records, relationships, and business rules |
| [Database](architecture/database.md) | SQLite persistence, SQLAlchemy models, transactions, and Alembic migrations |
| [Backend](architecture/backend.md) | FastAPI modules, services, repositories, and domain logic |
| [Frontend](architecture/frontend.md) | Flutter feature structure, state management, bootstrap, and navigation |
| [API design](architecture/api-design.md) | REST endpoints, request and response contracts, and errors |
| [Authentication](architecture/authentication.md) | Credentials, sessions, and Web and native authentication flows |
| [Security](architecture/security.md) | Trust boundaries, authorization, privacy, and known security limitations |

## Features

### Travel history

| Document | Covers |
| --- | --- |
| [Explore](features/explore.md) | Browsing, searching, filtering, and registering travel records |
| [Countries](features/countries.md) | Country visits and destination details |
| [Cities](features/cities.md) | City visits and explicit links to country visits |
| [Residences](features/residences.md) | Residence periods and overlap confirmation |
| [Flights](features/flights.md) | Flight records, aviation catalogs, and flight timing |
| [Trips](features/trips.md) | Journey organization and date-compatible suggestions |
| [Trip associations](features/trip-associations.md) | Explicit links between Trips, visits, and flights |
| [Wishlist](features/wishlist.md) | Independent country and city wishlist entries |
| [Map](features/map.md) | Geographic layers, flight routes, search, and selection |
| [Statistics](features/statistics.md) | Geographic, aviation, and Trip metrics |

### Identity, account, and instance management

| Document | Covers |
| --- | --- |
| [Authentication](features/authentication.md) | First-run setup, registration, login, and session lifecycle |
| [Profile](features/profile.md) | Personal overview and access to account settings |
| [Account management](features/account-management.md) | Personal information, password changes, sessions, and account deletion |
| [Preferences](features/preferences.md) | Appearance, units, country-counting systems, and continent assignments |
| [Administration](features/administration.md) | Instance settings, server overview, and user management |
| [Personal data export](features/personal-data-export.md) | Portable JSON format, record identities, and export workflow |
| [Personal data import](features/personal-data-import.md) | Preview, catalog resolution, conflicts, and transactional merge |
| [Privacy](features/privacy.md) | Personal data handling, legal information, and privacy boundaries |

## Deployment and operations

The Docker guides describe the source-based self-hosting workflow introduced in M10. Consult the documented prerequisites and limitations before exposing an instance publicly.

| Document | Covers |
| --- | --- |
| [Docker](deployment/docker.md) | Image builds, Compose services, catalog initialization, and startup |
| [Configuration](deployment/configuration.md) | Environment variables, secrets, origins, and persistent storage |
| [Backup and restore](deployment/backup-restore.md) | Instance data protection and recovery considerations |
| [Updating](deployment/updating.md) | Source updates, migrations, validation, and rollback considerations |
| [Troubleshooting](deployment/troubleshooting.md) | Startup, configuration, catalog, and connectivity problems |

Personal data export is not a substitute for an instance backup. See the respective guides for their scope and recovery limitations.

## Development

| Document | Covers |
| --- | --- |
| [Getting started](development/getting-started.md) | Development environment, database initialization, and local execution |
| [Conventions](development/conventions.md) | Code organization, naming, architecture, and documentation conventions |
| [Testing](development/testing.md) | Automated tests, regression checks, platform validation, and proposed CI gates |
| [Contributing](development/contributing.md) | Contribution workflow, review expectations, and responsible reporting |

## Architecture decisions

The [ADR index](decisions/README.md) records the rationale and consequences of major design choices, including independent travel records, explicit Trip associations, catalog strategy, authentication, SQLite, mapping, geographic counting, portable identities, transactional import, and source-based Docker distribution.

Architecture guides describe how the system works. ADRs explain why a particular approach was chosen. An accepted decision does not imply that every implementation or validation task is complete.

## Reference data

[Geographic and aviation reference data](GEOGRAPHY_DATA.md) documents both catalog families, their sources, generation and maintenance. For flight-specific behavior and deployment, see [Flights](features/flights.md) and [Docker deployment](deployment/docker.md). Catalog changes must preserve identifiers and account for source licensing, attribution, and existing travel records.

## Diagrams

The [diagram guide](diagrams/README.md) defines the directory structure and file conventions for editable Draw.io sources and SVG exports. Diagram creation remains pending; the guide does not represent a completed set of architecture or workflow diagrams.

## Documentation maintenance

Update the relevant guide whenever a change affects domain rules, persistence, API contracts, user workflows, security, or deployment procedures. Record significant architectural decisions in an ADR and update affected diagrams when available.

Write in clear English, preserve exact technical identifiers, and link to the document responsible for a subject instead of duplicating its details. Distinguish implemented behavior, known limitations, and planned work. Check technical claims against the source and tests, and verify relative links when documents are added, moved, or renamed.
