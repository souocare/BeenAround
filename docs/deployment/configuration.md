# Configuration

BeenAround separates deployment configuration from application settings, persistent instance settings and client preferences. Server secrets belong in the backend environment, never in the Flutter Web bundle.

For installation instructions, see [Docker Deployment](docker.md). For recovery procedures, see [Backup and Restore](backup-restore.md).

## Configuration sources

Backend settings are defined in `backend/app/core/config.py` using Pydantic Settings. The environment prefix is `BEENAROUND_`. Names are case-insensitive, empty environment values are ignored, unknown fields are ignored, and validation errors are configured to hide input values.

For source-based development, the settings model reads the repository-root `.env` using UTF-8. Process environment variables take precedence over dotenv values, which take precedence over model defaults. Explicit constructor arguments take precedence over these sources when constructing a custom `Settings` instance.

Docker Compose injects the selected environment file into both backend services. Compose interpolation and container environment injection are separate mechanisms: changing `BEENAROUND_ENV_FILE` selects the backend environment file but does not automatically select a different Compose interpolation file.

`get_settings()` caches the settings instance. The database engine is initialized separately at module import time. Passing custom settings to `create_app()` does not replace that engine or automatically override route dependencies that use `get_settings()`.

## Backend settings

The defaults below belong to the Python settings model, not necessarily to the Docker image or `.env.example`.

| Environment variable | Type | Model default | Purpose |
| --- | --- | --- | --- |
| `BEENAROUND_APP_NAME` | String | `BeenAround` | API title and deployment name used by administration diagnostics. |
| `BEENAROUND_ENVIRONMENT` | Enum | `development` | `development`, `testing` or `production`; controls production validation and cookie security. |
| `BEENAROUND_DEBUG` | Boolean | `false` | FastAPI debug mode. |
| `BEENAROUND_LOG_LEVEL` | Enum | `info` | Docker Uvicorn log level; accepts `critical`, `error`, `warning`, `info`, `debug`. |
| `BEENAROUND_SECRET_KEY` | Optional string | Unset | Signing key for native access tokens. |
| `BEENAROUND_ACCESS_TOKEN_EXPIRE_MINUTES` | Positive integer | `15` | Lifetime of newly issued native access tokens. |
| `BEENAROUND_SESSION_IDLE_EXPIRE_DAYS` | Positive integer | `30` | Configured session lifetime used when creating sessions and setting Web cookie Max-Age. |
| `BEENAROUND_DATABASE_URL` | String | Absolute SQLite URL under backend `data/beenaround.db` | SQLAlchemy database connection. |
| `BEENAROUND_PUBLIC_URL` | Optional HTTP(S) URL | Unset | Declared public origin, validated against trusted CSRF origins in production. |
| `BEENAROUND_CSRF_ALLOWED_ORIGINS` | JSON array of strings | `[]` | Trusted origins for unsafe requests carrying Web session cookies. |
| `BEENAROUND_CORS_ALLOWED_ORIGINS` | JSON array of strings | `[]` | Optional cross-origin browser access outside production. |

Use JSON arrays for origin lists, not comma-separated strings. The public URL is a validation setting; it does not configure a listener, redirect requests, provision TLS or determine the release Web client's API address.

The Docker backend image defaults to `production` and `sqlite:////data/beenaround.db`. The supplied `.env.example` also selects production, with placeholder HTTPS origins and an empty secret. It must be customized before use. Compose explicitly overrides the database URL for both backend services, regardless of the value in the selected environment file.

The Docker command reads `BEENAROUND_LOG_LEVEL` directly from the process environment, defaulting to `info`. The settings field does not itself configure Python logging when running outside that command.

### Declared but inactive settings

The following fields are accepted and validated by the settings model, but have no identified runtime consumers in the current backend implementation.

| Environment variable | Default | Validation |
| --- | --- | --- |
| `BEENAROUND_LOGIN_RATE_LIMIT_WINDOW_SECONDS` | `900` | Positive integer |
| `BEENAROUND_LOGIN_RATE_LIMIT_IP_ATTEMPTS` | `20` | Positive integer |
| `BEENAROUND_LOGIN_RATE_LIMIT_IDENTIFIER_ATTEMPTS` | `10` | Positive integer |
| `BEENAROUND_OPERATOR_NAME` | Unset | Optional trimmed string, maximum 200 characters |
| `BEENAROUND_PRIVACY_CONTACT_EMAIL` | Unset | Optional trimmed string, maximum 320 characters |
| `BEENAROUND_PRIVACY_POLICY_URL` | Unset | Optional HTTP(S) URL |
| `BEENAROUND_TERMS_OF_USE_URL` | Unset | Optional HTTP(S) URL |

Blank optional operator text is normalized to null. The contact field is not an email-address validator. Legal URL fields are not restricted to origins by the public URL validator.

Setting the rate-limit fields does not enable login throttling. Setting operator or legal fields does not replace the bundled legal documents or publish operator contact details. Do not rely on these fields as implemented security or legal controls.

## Production validation

When `BEENAROUND_ENVIRONMENT=production`, settings construction rejects:

- Enabled debug mode.
- Missing signing secret or a secret shorter than 32 UTF-8 bytes.
- An empty trusted CSRF origin list.
- Any trusted CSRF origin using HTTP rather than HTTPS.
- A configured public URL whose normalized origin is absent from the trusted CSRF list.
- A nonempty CORS origin list.

The public URL is optional even in production. Positive lifetime and rate-limit values, valid environment and log-level enums, and origin validation apply in all environments.

These checks validate configuration, not the actual network. They do not verify certificates, proxy routing, firewall rules or whether the installation is safe for public Internet exposure.

## Authentication

Generate a unique, high-entropy secret for each installation, for example:

```bash
openssl rand -hex 32
```

Store the output in the private environment file as `BEENAROUND_SECRET_KEY`. Do not reuse the example value, commit the secret or include it in support logs. The minimum byte length is not an entropy check.

Native access tokens are signed using HS256 and include user and session identifiers, token type, issue time and expiry. The token service requires at least 32 UTF-8 bytes even outside production. Missing secrets cause mobile login to return HTTP 503; a short nonempty development secret is not a valid alternative.

Changing the signing key invalidates access tokens signed with the previous key. It is not equivalent to revoking all persistent authentication sessions. Changing the access-token lifetime affects newly issued tokens rather than rewriting existing token claims.

Session creation stores an expiry calculated from the configured session lifetime. Resolution rejects expired or revoked sessions. Do not interpret the setting name as a guarantee of sliding expiration on every request. Existing persisted expiry timestamps and already-issued browser cookies are not automatically rewritten by changing an environment variable.

### Web session cookie

| Attribute | Value |
| --- | --- |
| Name | `beenaround_session` |
| Path | `/api/v1` |
| Domain | Not explicitly set (host-only) |
| HttpOnly | Enabled |
| SameSite | `Lax` |
| Secure | Enabled except in `development` |
| Max-Age | Session lifetime in days multiplied by 86,400 |

Cookie removal uses the same path and security attributes. The `testing` environment also uses Secure cookies. Cookie security is determined by the configured environment, not by forwarded scheme headers.

### CSRF and CORS

CSRF middleware protects requests carrying the Web session cookie except `GET`, `HEAD` and `OPTIONS`. It applies even when such a request also contains bearer authentication. Requests without that cookie bypass this middleware, but remain subject to endpoint authentication and authorization.

The `Origin` header takes precedence. Only when it is absent is the origin extracted from `Referer`. An invalid or untrusted Origin cannot fall back to a trusted Referer. Missing headers or an empty trusted list fail closed for protected requests, returning HTTP 403 with `Invalid request origin.`

Origin normalization accepts HTTP(S), lowercases scheme and hostname, removes default ports and accepts an empty path or `/`. Credentials, non-root paths, nonempty queries and fragments are rejected. Non-default ports remain significant. Equivalent configured origins are deduplicated.

CORS is separate from CSRF. Outside production, a nonempty CORS list enables credentialed CORS middleware for GET, POST, PUT, PATCH, DELETE, OPTIONS and HEAD, with all request headers allowed. Configure only the origins needed for development. CORS does not replace CSRF checks or API authorization.

## Docker Compose settings

These variables configure Compose rather than the backend settings model.

| Variable | Compose fallback | Purpose |
| --- | --- | --- |
| `BEENAROUND_ENV_FILE` | `.env` | Environment file injected into migration and API services. |
| `BEENAROUND_DATA_DIR` | `./data` | Host directory mounted at `/data` in both backend services. |
| `BEENAROUND_CATALOG_DIR` | `./data/catalogs` | Host aviation snapshot directory mounted read-only at `/catalogs` in the migration service. |
| `BEENAROUND_BIND_ADDRESS` | `127.0.0.1` | Host address on which the Web port is published. |
| `BEENAROUND_WEB_PORT` | `8080` | Published host port mapped to Nginx port 80. |

The catalog directory fallback does not follow changes to `BEENAROUND_DATA_DIR`. Set both explicitly when relocating storage. The API has no published host port in the supplied Compose manifest.

For the standalone catalog initialization script, `BEENAROUND_AVIATION_CATALOG_DIR` defaults to `data/catalogs`, relative to the working directory. The explicit `--aviation-catalog-dir` argument takes precedence. Compose supplies `/catalogs` through this argument, so the standalone variable does not change the Compose mount.

## Database configuration

The source default points to `backend/data/beenaround.db`. The Compose deployment uses the absolute container URL:

```text
sqlite:////data/beenaround.db
```

The host directory is selected through `BEENAROUND_DATA_DIR`, not by substituting a host path into the container database URL. Both backend services run as UID/GID 10001 and need access to the database directory and SQLite journal files.

The engine creates missing parent directories for file-backed SQLite, enables foreign keys and sets a 5000 ms busy timeout on connections. It uses connection pre-ping. The connection configuration does not explicitly select WAL mode.

Alembic reads the same settings URL. Compose runs migrations and catalog initialization in `beenaround-migrate` before starting the API. FastAPI does not apply migrations in its lifespan. See [Docker Deployment](docker.md) for initialization and [Backup and Restore](backup-restore.md) before relocating or modifying persistent data.

## Client configuration

### Flutter Web

The release Web application derives its server address from `Uri.base.origin`, then constructs `/api/v1/` on that origin. No API URL needs to be embedded in the production bundle. The supplied Nginx configuration forwards `/api/` to the internal API service.

`BEENAROUND_API_URL` is a Dart compile-time value used only in Web debug mode, for example:

```bash
flutter run -d chrome --dart-define=BEENAROUND_API_URL=http://localhost:8000
```

For cross-origin debugging, configure the actual Flutter browser origin in both the backend CORS and CSRF lists as appropriate. Use development mode for HTTP. This override is not a Docker runtime environment variable.

### Native clients

The selected server is stored through `SharedPreferencesAsync` under `beenaround.server_url`. Loading parses the stored value; clearing removes the preference. The server address represents an origin, not an API endpoint. HTTP and HTTPS are accepted by the parser, with a hostname and no credentials, query, fragment or non-root path. The API path is appended automatically.

Use HTTPS for real travel histories and credentials. Parser acceptance of HTTP does not establish that every native platform permits cleartext connections.

### HTTP limits

| Setting | Default |
| --- | --- |
| Dio connect timeout | 10 seconds |
| Dio send timeout | 15 seconds |
| Dio receive timeout | 15 seconds |
| Nginx upstream connect timeout | 10 seconds |
| Nginx upstream send/read timeout | 60 seconds each |
| Nginx request body limit | 20 MiB |

Individual requests can override Dio defaults. Personal data import uses longer send and receive timeouts of two minutes, but the Nginx upstream read timeout remains 60 seconds between reads. External proxies may impose additional limits. These are implementation settings, not general environment variables.

## Deployment examples

Start with `.env.example`, restrict access to the resulting `.env` and generate a unique secret. The examples below show only the values relevant to each topology; retain the other appropriate settings from the example file.

### Local Docker installation over HTTP

```dotenv
BEENAROUND_ENVIRONMENT=development
BEENAROUND_DEBUG=false
BEENAROUND_PUBLIC_URL=http://localhost:8080
BEENAROUND_CSRF_ALLOWED_ORIGINS=["http://localhost:8080"]
BEENAROUND_CORS_ALLOWED_ORIGINS=[]
BEENAROUND_BIND_ADDRESS=127.0.0.1
BEENAROUND_WEB_PORT=8080
```

Open the application using the configured origin. `localhost` and `127.0.0.1` are different origins; changing the browser address requires a matching trusted origin.

### Private LAN or Tailscale access

For a temporary HTTP deployment on a trusted private network, use development mode and replace the public URL and CSRF list with the actual reachable HTTP origin. Bind to the intended host interface rather than loopback if remote devices connect directly. Restrict access using host firewall rules or private-network access controls.

For example, with a host address of `192.168.1.50`:

```dotenv
BEENAROUND_ENVIRONMENT=development
BEENAROUND_DEBUG=false
BEENAROUND_PUBLIC_URL=http://192.168.1.50:8080
BEENAROUND_CSRF_ALLOWED_ORIGINS=["http://192.168.1.50:8080"]
BEENAROUND_BIND_ADDRESS=192.168.1.50
BEENAROUND_WEB_PORT=8080
```

For direct Tailscale access, substitute the actual tailnet address and origin. A private network is not a substitute for application-level HTTPS; plain HTTP uses non-Secure Web cookies. Prefer a trusted HTTPS endpoint for regular use.

### HTTPS behind a reverse proxy

```dotenv
BEENAROUND_ENVIRONMENT=production
BEENAROUND_DEBUG=false
BEENAROUND_PUBLIC_URL=https://travel.example.com
BEENAROUND_CSRF_ALLOWED_ORIGINS=["https://travel.example.com"]
BEENAROUND_CORS_ALLOWED_ORIGINS=[]
BEENAROUND_BIND_ADDRESS=127.0.0.1
BEENAROUND_WEB_PORT=8080
```

Replace the example hostname and supply the generated signing secret. This bind address assumes a reverse proxy on the same host that can reach the published port. Other proxy topologies require an appropriate reachable address and network restrictions.

The external proxy must terminate TLS and forward the application and API through the same public origin. The supplied Nginx container listens on HTTP port 80; setting an HTTPS public URL does not enable TLS there. Uvicorn is launched with proxy headers disabled. Do not assume forwarded client addresses are trusted or used for login throttling.

Production validation is necessary but not sufficient for public exposure. The current deployment is intended for private self-hosting pending further security review.

## Persistent instance settings

Administrators manage the instance name, optional description and public registration policy through the application. These values are persisted in the database, not loaded from `.env`. The initial singleton defaults to `BeenAround`, no description and public registration disabled.

`BEENAROUND_APP_NAME` is distinct from the persisted instance name. Changing it does not rename an existing instance. Public registration is controlled by the persisted policy and first-run setup state, not by an environment variable. Missing persistent settings are not silently recreated by ordinary reads.

See [Administration](../features/administration.md) for the API and administrative workflow. Personal appearance, language, distance units and geographical counting preferences belong to user preferences; see [Preferences](../features/preferences.md).

## Applying changes

Edit the private environment file or Compose interpolation settings, then recreate the affected containers. A simple container restart does not reload changed environment injection. For a configuration-only change using existing images, the following command is available from the repository root:

```bash
docker compose up -d --no-build --pull never
```

Review whether the change requires stopping existing writers first, especially for database relocation, migration or storage changes. Follow the backup and update procedures for those operations. Check service status and logs after recreation; do not share unredacted environment dumps or rendered Compose configuration.

Keep environment files permission-restricted (for example `chmod 600 .env` on Unix hosts). The repository excludes local environment files, databases and runtime data; custom secret filenames and paths still require operator care. Docker administrators can inspect container environments, so restrict Docker access as well.

## Verification and limitations

`tests/test_config.py` covers valid production configuration, several invalid configurations, origin deduplication, optional development secrets and secret representation hiding. `tests/test_csrf.py` covers normalization, trusted and untrusted origins, missing headers, Referer fallback and Origin precedence. Authentication and account API tests include cookie behavior and CSRF-protected operations. The identified configuration test matrix does not explicitly cover production CORS rejection or every optional field.

After configuration changes, verify the migration service completes, the API health endpoint responds, Web login and authenticated mutations work at the actual origin, native authentication works where used, and stored records remain available. Health alone does not establish database readiness or correct authentication.

The declared rate-limit and operator/legal settings remain inactive in the inspected implementation. Public Internet hardening, proxy behavior under long imports and deployment-specific TLS verification require further validation.
