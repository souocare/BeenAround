# BeenAround

**Your travels. Your history. Your world.**

BeenAround is an open-source, self-hosted app for keeping track of the places you've been, the flights you've taken, and the trips you've made.

Inspired by apps like [Been](https://been.travel/) and [Flighty](https://flighty.com/), it brings your travel history together in one place. You can record visits to countries and cities, keep a flight history, organize trips, and see your travels on an interactive map.

I wanted a travel tracker that lets me look back on where I've been without depending on someone else's service to store my travel history. BeenAround is my attempt to build one.

> [!NOTE]
> BeenAround is under active development and is not yet ready for production use.

## Screenshots

<p align="center">
  <img src="docs/images/app_main.png" alt="BeenAround application preview" width="85%">
</p>

## Features

BeenAround is organized around five main sections.

### Explore

Keep a record of the countries and cities you've visited, including multiple visits to the same place. You can also track previous residences, browse your flight history, and maintain a wishlist of places you'd like to visit.

### Trips

Group your visits and flights into trips to organize your travel history.

Travel records exist independently of trips, so you can record a visit or flight without creating a trip first. The same record can also be associated with multiple trips.

### Map

See your travel history on an interactive world map, including visited countries and cities, airports, flight routes, and wishlist destinations.

The map uses MapLibre and geographic data from open sources.

### Statistics (in development)

Explore your travel history through geographical coverage, travel patterns, and aviation statistics.

The Statistics section is being developed incrementally, with additional insights planned for future releases.

### Profile (in development)

Manage your account and application preferences.

Profile currently includes basic user information, appearance settings, and sign-out. Additional account management, privacy controls, and personal data export are planned.

BeenAround supports multiple users, each with their own travel history. Personal travel data is private by default.

## Tech stack

BeenAround uses Flutter for the frontend and FastAPI for the backend.

| Area | Technologies |
|---|---|
| Frontend | Flutter, Dart |
| State management | flutter_bloc |
| Networking | Dio |
| Navigation | Adaptive Flutter navigation |
| Maps | MapLibre |
| Backend | Python, FastAPI |
| Database | SQLite, SQLAlchemy 2 |
| Validation | Pydantic |
| Migrations | Alembic |
| Testing | pytest, Flutter tests |
| Code quality | Ruff, Dart and Flutter static analysis |
| Deployment | Docker, Docker Compose |
| Web server | Nginx |

The interface uses Material 3 alongside custom components and platform-specific interactions. It supports adaptive layouts, glass effects, and both dark and light themes.

The code is organized by feature, with separate responsibilities for presentation, application logic, domain rules, and data access where appropriate.

For more details, see the [architecture documentation](docs/architecture/overview.md).

## Development status

The main travel-tracking features are implemented, including Explore, Trips, Flights, and the interactive Map.

Development is ongoing, with current work focused on:

- Completing Statistics and Profile.
- Preparing a Docker Compose deployment.
- Improving security and preparing the application for production use.
- Adding data import/export and administration features.
- Expanding automated testing and cross-platform validation.
- Reviewing and completing the technical documentation.

Shared trips, additional statistics, and integrations with external services are possible future additions.

## Getting started

BeenAround can be self-hosted using Docker Compose. Both the backend and the web application are built directly from the source code.

### Requirements

- Docker
- Docker Compose v2
- Git

### Installation

Clone the repository:

```bash
git clone https://github.com/souocare/BeenAround.git
cd BeenAround
```

Create the environment configuration:

```bash
cp .env.example .env
chmod 600 .env
```

Generate a secret key:

```bash
openssl rand -hex 32
```

Edit `.env` and set `BEENAROUND_SECRET_KEY` to the generated value.

For a local installation over HTTP, configure the following values:

```env
BEENAROUND_ENVIRONMENT=development
BEENAROUND_PUBLIC_URL=http://localhost:8080
BEENAROUND_CSRF_ALLOWED_ORIGINS=["http://localhost:8080"]
BEENAROUND_BIND_ADDRESS=127.0.0.1
BEENAROUND_WEB_PORT=8080
```

Prepare the persistent data directory:

```bash
mkdir -p data/catalogs
sudo chown 10001:10001 data
sudo chmod 700 data
```

Build and start BeenAround:

```bash
docker compose build
docker compose up -d --no-build --pull never
```

Once the services are running, open `http://localhost:8080` in your browser and follow the initial setup to create your administrator account.

Database migrations and reference catalog initialization are handled automatically during startup.

> [!NOTE]
> Country and city catalogs are included. Airport and airline catalogs currently require separately provisioned data snapshots. Without these snapshots, aviation functionality is limited.

### Remote access

By default, BeenAround is only accessible from the host machine.

To access the application from another device, configure the bind address, public URL, and allowed CSRF origins in `.env`.

For production deployments, use HTTPS and production environment settings.

> [!WARNING]
> BeenAround is under active development. Do not expose the application directly to the public Internet until the production security review is complete.

### Updating

Before updating, create a backup of your database.

Pull the latest changes and rebuild the application:

```bash
git pull --ff-only
docker compose build
docker compose up -d --no-build --pull never
```

Your database and configuration are preserved in `data/` and `.env`.

Database migrations are applied automatically when required.

### Managing the application

| Command | Description |
|---|---|
| `docker compose ps -a` | View service status |
| `docker compose logs -f` | View application logs |
| `docker compose down` | Stop the application |
| `docker compose up -d --no-build --pull never` | Start the application |

### Further documentation

- [Docker deployment](docs/deployment/docker.md)
- [Configuration](docs/deployment/configuration.md)
- [Backup and restore](docs/deployment/backup-restore.md)
- [Local development](docs/development/getting-started.md)

## About this project

BeenAround started as a personal project. I wanted a travel tracker that worked the way I liked, but I also wanted an opportunity to put more of my software engineering knowledge into practice.

During my Master's degree, I studied software architecture and design principles that I haven't always had the chance to apply extensively in my professional work. Building BeenAround gives me a way to revisit those concepts and work through the decisions involved in designing an application from scratch.

It's also a chance to improve my Python, Flutter, and Dart skills and get more experience with full-stack development, testing, and self-hosting.

I'm building the app for myself first, but I'm making it open-source in case others find it useful or want to contribute.

### AI-assisted development

I use AI tools throughout the development of BeenAround, mainly for implementation, debugging, code reviews, documentation, and discussing different approaches to technical problems.

The project's direction, requirements, architecture, and design decisions are my own. AI helps me work through the implementation, but I review and adapt its suggestions rather than accepting them without understanding what they do.

Learning is a big part of why I'm building this project. I want to understand the code I'm writing, the trade-offs behind architectural decisions, and how to improve the application as it grows.

## Documentation

The [`docs/`](docs/README.md) directory contains the technical documentation for BeenAround.

It covers the application architecture, domain model, API, individual features, security, and development practices.

You can start with:

- [Architecture overview](docs/architecture/overview.md)
- [Domain model](docs/architecture/domain-model.md)
- [Feature documentation](docs/README.md#features)
- [Development setup](docs/development/getting-started.md)
- [Testing](docs/development/testing.md)
- [Architecture decisions](docs/decisions/README.md)

Deployment documentation covers Docker installation, environment configuration, updates, backups, and database recovery.

UML diagrams will be added as the documentation evolves.

## Contributing

BeenAround is currently a personal project, but feedback and contributions are welcome.

If you find a bug, have a suggestion, or want to help with development, feel free to open an issue.

For larger changes, please open an issue first so we can discuss the approach before implementation.

See the [contributing guide](docs/development/contributing.md) for development conventions, testing requirements, and contribution guidelines.

## Acknowledgements

BeenAround takes inspiration from two applications:

- [Been](https://been.travel/) for tracking visited countries and travel history.
- [Flighty](https://flighty.com/) for flight information and aviation tracking.

The project also uses geographic and aviation data from:

- [OpenStreetMap](https://www.openstreetmap.org/)
- [Natural Earth](https://www.naturalearthdata.com/)
- [GeoNames](https://www.geonames.org/)
- [OurAirports](https://ourairports.com/)

BeenAround is an independent project and is not affiliated with or endorsed by the applications mentioned above.

Geographic data and mapping services are subject to their respective licenses and attribution requirements.

## License

The BeenAround source code is licensed under the MIT License.

See the [LICENSE](LICENSE) file for details.

Third-party libraries, geographic datasets, and aviation datasets
remain subject to their respective licenses and attribution requirements.