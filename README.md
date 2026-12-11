<p align="center">
  <img src="assets/branding/logo_beenaround_compact.png" alt="BeenAround logo" width="120">
</p>

# BeenAround

**Your travels. Your history. Your world.**

BeenAround is an open-source, self-hosted travel tracker for recording the places you've been, the flights you've taken, and the trips you've made.

Inspired by [Been](https://been.travel/) and [Flighty](https://flighty.com/), it brings personal travel history together without requiring a third-party service to store it.

> [!NOTE]
> BeenAround is under active development. The core travel-tracking features and source-based Docker deployment are implemented, but public distribution and production security validation are still in progress. There is no tagged release yet.

## Screenshots

<p align="center">
  <img src="docs/images/app_main.png" alt="BeenAround application preview" width="85%">
</p>

## Features

### Explore

Record country and city visits, including repeat visits and approximate dates. Keep track of previous residences, planned and completed flights, and a wishlist of destinations. Airport transit does not automatically count as a country visit.

### Trips

Organize visits and flights into journeys. Travel records exist independently of trips and can belong to more than one trip. Associations are explicit: BeenAround can suggest compatible trips, but does not link records automatically.

### Map

Explore visited countries, cities, residences, airports, flight routes, and wishlist destinations on an interactive world map. MapLibre renders locally bundled geographic boundaries. Flight routes represent geographic connections rather than recorded aircraft trajectories.

### Statistics

Explore geographic coverage, travel history, and aviation statistics, including distances and airport activity. Aviation statistics are based on completed flights. Geographic counting and continent preferences are available in Profile, although their integration across all views is not yet complete.

### Profile

Manage account details, passwords, active sessions, appearance and other preferences. Export personal travel data as JSON, preview an import before applying it, or delete your account. Administrators can manage users, registration settings, and instance information.

## Privacy and ownership

Each user has a separate travel history. Personal records are private by default, and sharing trips between users is not yet supported.

The core travel-tracking experience uses local reference catalogs rather than external geographic lookup services. BeenAround does not continuously track your location. Self-hosting gives you control over where the database is stored, but securing the server, managing access, and protecting backups remain the instance operator's responsibility.

Personal data exports are portable travel records, not full instance backups. See [privacy](docs/features/privacy.md), [personal data export](docs/features/personal-data-export.md), and [backup and restore](docs/deployment/backup-restore.md).

## Getting started

BeenAround currently uses Docker Compose to build the backend and web application from source. The instructions below are for a local evaluation on the host machine, not a public Internet deployment.

### Requirements

- Docker and Docker Compose v2.
- Git and access to the repository.
- OpenSSL (or another secure secret generator).
- The normalized airport and airline catalog snapshots described below.

### 1. Clone the repository

```bash
git clone https://github.com/souocare/BeenAround.git
cd BeenAround
```

### 2. Configure the instance

For a new installation, create the environment file:

```bash
cp .env.example .env
chmod 600 .env
openssl rand -hex 32
```

Set `BEENAROUND_SECRET_KEY` in `.env` to the generated value. Keep this secret private. Do not overwrite an existing environment file when updating an instance.

The example configuration defaults to production and expects HTTPS. For local HTTP evaluation only, set:

```dotenv
BEENAROUND_ENVIRONMENT=development
BEENAROUND_DEBUG=false
BEENAROUND_PUBLIC_URL=http://localhost:8080
BEENAROUND_CSRF_ALLOWED_ORIGINS=["http://localhost:8080"]
BEENAROUND_BIND_ADDRESS=127.0.0.1
BEENAROUND_WEB_PORT=8080
```

Keep the remaining example settings, including the container database path. Use the same origin when opening the application.

### 3. Prepare the data directory and catalogs

```bash
mkdir -p data/catalogs
```

Place the normalized snapshots in the catalog directory:

```text
data/catalogs/airports.json.zip
data/catalogs/airlines.json.zip
```

Country and city catalogs are included with the source. Aviation snapshots are currently provisioned separately and are not published as release assets. Raw upstream CSV files are not a substitute for these snapshots. See [reference data preparation](docs/GEOGRAPHY_DATA.md) for the import and export tools used to build them.

> [!IMPORTANT]
> On a fresh database, missing aviation snapshots cause catalog initialization to fail. The API waits for successful initialization, so the web application will not start normally. Obtain or prepare both snapshots before continuing.

On a Linux host using the default data directory, prepare its permissions for the backend container's user:

```bash
sudo chown 10001:10001 data
sudo chmod 700 data
```

Ensure the catalog directory and archives are readable by that user. Bind-mount permissions can differ on Docker Desktop and other host configurations; see the [Docker guide](docs/deployment/docker.md).

### 4. Build and start

```bash
docker compose build
docker compose up -d --no-build --pull never
docker compose ps -a
```

The migration service applies database migrations and initializes reference catalogs. The API starts after that service succeeds, and the web service waits for a healthy API.

Open `http://localhost:8080` and follow the first-run setup to create an administrator account. Sign in after completing setup.

If initialization fails, inspect the logs:

```bash
docker compose logs beenaround-migrate
```

### Remote access

The default configuration binds the web service to loopback. The API is not published directly to the host. Nginx serves the web application and proxies API requests on the same origin.

For remote deployments, configure the bind address, public URL and CSRF origins for the intended access method. Use HTTPS and production settings for production deployments. Do not expose a development HTTP instance directly to the Internet.

Public Internet deployment is not recommended until the security review and release preparation are complete. See [configuration](docs/deployment/configuration.md) and [Docker deployment](docs/deployment/docker.md).

### Managing and updating an instance

| Command | Purpose |
| --- | --- |
| `docker compose ps -a` | Inspect service status |
| `docker compose logs -f` | Follow service logs |
| `docker compose down` | Stop and remove containers |
| `docker compose up -d --no-build --pull never` | Start existing local images |

Before updating, review the target revision and follow the [backup and restore guide](docs/deployment/backup-restore.md). Preserve the environment file, database, and catalog snapshots. Stop the application before an offline database backup or migration as described in the operational guides.

The source-based update workflow uses `git pull --ff-only`, `docker compose build`, and `docker compose up -d --no-build --pull never`. Follow the [updating guide](docs/deployment/updating.md) for the complete sequence, including migration and recovery considerations. Rebuilding an older image alone does not undo a database migration.

## Technology and architecture

| Area | Technologies |
| --- | --- |
| Client | Flutter, Dart, Material 3 |
| State management and networking | flutter_bloc, Dio |
| Maps | MapLibre |
| API | Python, FastAPI, Pydantic |
| Persistence | SQLite, SQLAlchemy 2, Alembic |
| Testing and analysis | pytest, Ruff, Flutter tests, Dart and Flutter analysis |
| Deployment | Docker Compose, Nginx |

The Flutter client targets iOS, Android and Web, with adaptive layouts and dark and light themes. Platform-specific validation is ongoing; native store releases are not announced here.

The backend centralizes business rules and ownership checks. The frontend separates presentation, application logic, domain models, and data access where appropriate. Trips organize independent records rather than owning their lifecycle.

See the [architecture overview](docs/architecture/overview.md) and [domain model](docs/architecture/domain-model.md).

## Documentation

Start with the [documentation index](docs/README.md).

| Topic | Guide |
| --- | --- |
| Architecture and API | [Overview](docs/architecture/overview.md), [API design](docs/architecture/api-design.md) |
| Authentication and security | [Authentication](docs/architecture/authentication.md), [Security](docs/architecture/security.md) |
| Installation and operations | [Docker](docs/deployment/docker.md), [Configuration](docs/deployment/configuration.md), [Troubleshooting](docs/deployment/troubleshooting.md) |
| Data maintenance | [Geographic and aviation reference data](docs/GEOGRAPHY_DATA.md) |
| Development | [Getting started](docs/development/getting-started.md), [Conventions](docs/development/conventions.md), [Testing](docs/development/testing.md) |
| Design decisions | [Architecture decision records](docs/decisions/README.md) |

Architecture and workflow diagrams are planned; their status is recorded in the [diagram index](docs/diagrams/README.md).

## Development status

The main travel-tracking features, account management, personal data import and export, administration, and source-based deployment are implemented. The current focus is release preparation: catalog distribution, security hardening, operational validation, automated quality gates, and cross-platform testing.

For a detailed overview of implemented features, current limitations, and planned improvements, see the [implementation status](docs/features/implementation-status.md).

Possible later additions include shared trips, richer planning, additional statistics, and external aviation integrations. Live flight tracking is not currently provided.

For local development outside Docker, follow the [development setup guide](docs/development/getting-started.md). It covers Python and Flutter setup, configuration, migrations, reference catalogs, and test commands.

## About this project

BeenAround started as a personal project. I wanted a travel tracker that worked the way I liked, but I also wanted an opportunity to put more of my software engineering knowledge into practice.

During my Master's degree, I studied software architecture and design principles that I haven't always had the chance to apply extensively in my professional work. Building BeenAround gives me a way to revisit those concepts and work through the decisions involved in designing an application from scratch.

It's also a chance to improve my Python, Flutter, and Dart skills and gain experience with full-stack development, testing, and self-hosting.

I'm building the app for myself first, but I'm making it open-source in case others find it useful or want to contribute.

### AI-assisted development

I use AI tools for implementation, debugging, code reviews, documentation, and discussing technical approaches. I set the project's direction, requirements, architecture, and design decisions, and review and adapt the suggestions rather than accepting them without understanding them.

Learning is a big part of why I'm building BeenAround. I want to understand the code, the trade-offs behind its design, and how to improve it as it grows.

## Contributing

Feedback and contributions are welcome. Once repository access permits, use issues to report bugs or propose improvements. Discuss larger changes before implementing them. Do not include private travel history, credentials, or personal exports in public reports.

See the [contributing guide](docs/development/contributing.md) for development practices and testing expectations. Report security-sensitive issues privately rather than posting exploit details or personal data publicly.

## Acknowledgements and data sources

BeenAround takes inspiration from Been and Flighty. It is an independent project and is not affiliated with or endorsed by either application.

The application uses geographic and aviation reference data from [Natural Earth](https://www.naturalearthdata.com/), [GeoNames](https://www.geonames.org/), [OurAirports](https://ourairports.com/), and [AviationShop Airline Codes](https://github.com/AviationShop/airline-codes). The country catalog is derived from ISO 3166-1 through pycountry. [MapLibre](https://maplibre.org/) provides map rendering.

Made with Natural Earth. GeoNames city data has been filtered, normalized and restructured and is attributed under CC BY 4.0. See the [data attributions](frontend/assets/legal/data_attributions.md) and [reference data documentation](docs/GEOGRAPHY_DATA.md) for source and license details.

## License

BeenAround source code is licensed under the MIT License. See [LICENSE](LICENSE).

Third-party software, geographic datasets, and aviation datasets remain subject to their respective licenses and attribution requirements.
