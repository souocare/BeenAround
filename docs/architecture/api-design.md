# REST API design

## Scope

BeenAround exposes a REST API through FastAPI. Web and native Flutter clients share the travel, account and administration contracts, but use different authentication transports.

This document describes the HTTP boundary and conventions across features. The registered routers in `backend/app/api/`, Pydantic schemas in `backend/app/schemas/` and generated OpenAPI definition remain the sources for exact request and response contracts. Feature documentation explains the associated workflows and domain rules.

## API structure and versioning

The root router uses `API_PREFIX` from `app/core/version.py`, currently `/api/v1`. The application version (`0.1.0`), API namespace (`v1`) and personal export format version (`1`) are separate concepts. Changing one does not automatically change the others.

The API namespace does not guarantee compatibility between arbitrary client and server releases. There is currently no automatic client-server version negotiation.

`create_app()` registers the root router, CSRF middleware and optional CORS middleware. The root router includes 17 feature routers:

| Module | Responsibility |
| --- | --- |
| `setup.py` | Initial administrator setup |
| `instance.py` | Public instance information |
| `auth.py` | Registration, authentication and sessions |
| `countries.py` | Country catalog and related Trips |
| `country_visits.py` | Country visits |
| `cities.py` | City catalog, resolution and related Trips |
| `city_visits.py` | City visits |
| `residences.py` | Residence history |
| `wishlist_entries.py` | Global wishlist |
| `trips.py` | Trip management |
| `trip_associations.py` | Explicit Trip associations |
| `airports.py` | Airport catalog |
| `airlines.py` | Airline catalog |
| `flights.py` | Flight records |
| `statistics.py` | Personal statistics |
| `account.py` | Account, preferences and personal data portability |
| `admin.py` | Instance administration |

Registration, account security and personal import are registered through nested routers.

### Health and startup

`GET /api/v1/health` returns `200 OK` with:

```json
{"status":"healthy"}
```

This confirms that the handler is reachable, not that the database, migrations or catalogs are operational. The client also checks setup status before proceeding to authentication. Administrative diagnostics provide additional information but require administrator authentication.

## Authentication and authorization

The API resolves ownership from the authenticated user, never from a client-supplied owner identifier. Shared catalogs are accessible to authenticated users; personal records remain scoped to their owner. Association operations check both endpoints of the relationship.

| Dependency | Responsibility |
| --- | --- |
| `CurrentUser` / `CurrentAuthentication` | Web-only authentication |
| `CurrentMobileUser` / `CurrentMobileAuthentication` | Native bearer authentication |
| `CurrentApiUser` | Active user authenticated through either transport |
| `CurrentApiAuthentication` | Active user and associated session |
| `AdminApiUser` / `require_api_admin` | Administrator authorization for either transport |

Web authentication uses the HttpOnly `beenaround_session` cookie, scoped to `/api/v1`, with `SameSite=Lax` and Secure enabled outside development. Cookie-bearing unsafe requests are subject to origin validation. The middleware checks the Origin header, falling back to Referer only when Origin is absent.

Native clients use bearer access tokens and rotating refresh credentials. The backend validates the associated persistent session and active account, not just the token signature. On unified endpoints, an explicit Authorization header takes precedence over cookies. Malformed or invalid bearer credentials do not trigger cookie fallback.

Missing or invalid authentication returns `401`; bearer authentication failures include `WWW-Authenticate: Bearer`. Administrator authorization failures return `403`. Private resource lookups may return `404` to avoid disclosing another user's records.

See [Authentication architecture](authentication.md) and [Security](security.md).

## Endpoint reference

All paths below are relative to `/api/v1`. The tables describe available operations rather than duplicating every schema field or possible response.

### Setup, instance and authentication

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/health` | API reachability |
| GET | `/setup/status` | Determine whether setup is required |
| POST | `/setup` | Create the initial administrator |
| GET | `/instance` | Public instance information |
| POST | `/auth/register` | Register when public registration is enabled |
| POST | `/auth/login` | Start a Web session |
| GET | `/auth/me` | Resolve Web identity |
| POST | `/auth/logout` | Revoke Web session and clear cookie |
| POST | `/auth/mobile/login` | Issue native credentials |
| GET | `/auth/mobile/me` | Resolve native identity |
| POST | `/auth/mobile/refresh` | Rotate refresh credentials |
| POST | `/auth/mobile/logout` | Revoke native session |
| GET | `/auth/sessions` | List active sessions |
| DELETE | `/auth/sessions/others` | Revoke other sessions |
| DELETE | `/auth/sessions/{session_id}` | Revoke a selected other session |

Setup and registration return `201` without establishing a login session. Registration is subject to setup completion and the instance registration policy. Session management uses unified authentication; the current session cannot be revoked through the other-session management operations.

### Shared catalogs

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/countries` | Complete country catalog |
| GET | `/countries/{code}` | Country by alpha-2 code |
| GET | `/countries/{code}/trips` | User's related Trips |
| GET | `/cities` | Search or browse within a country |
| GET | `/cities/countries` | Country city counts |
| POST | `/cities/resolve` | Resolve city references without creating records |
| GET | `/cities/{city_id}/trips` | User's related Trips |
| GET | `/airports` | Airport search |
| GET | `/airports/{airport_id}` | Airport detail |
| GET | `/airlines` | Airline search or browsing |
| GET | `/airlines/{airline_id}` | Airline detail |

Catalog identifiers refer to shared reference data. Related Trip queries still return only the authenticated user's records. City resolution uses POST to accept a request body, not to mutate the catalog.

### Personal travel records

| Resource | Collection operations | Individual operations |
| --- | --- | --- |
| `/country-visits` | GET, POST | PATCH, DELETE `/{visit_id}` |
| `/city-visits` | GET, POST | PATCH, DELETE `/{visit_id}` |
| `/residences` | GET, POST | GET, PATCH, DELETE `/{residence_id}` |
| `/wishlist` | GET, POST | GET, PATCH, DELETE `/{entry_id}` |
| `/flights` | GET, POST | GET, PATCH, DELETE `/{flight_id}` |
| `/trips` | GET, POST | GET, PATCH, DELETE `/{trip_id}` |

Country and city visit dates retain their recorded precision. City visits can explicitly reference a country visit; this may require confirmation of a country date expansion. Residences have their own date and overlap rules. Wishlist creation can atomically add one or two explicitly requested destinations and returns separate `created` and `existing` collections.

Flight details include derived timing information where airport time zones and recorded local times permit it. Clients must not substitute the device time zone for airport time zones. Flight registration does not automatically create visits.

### Trip associations

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/trips/{trip_id}/country-visits` | List linked country visits |
| POST | `/trips/{trip_id}/country-visits` | Link existing country visit |
| DELETE | `/trips/{trip_id}/country-visits/{visit_id}` | Remove link |
| GET | `/trips/{trip_id}/city-visits` | List linked city visits |
| POST | `/trips/{trip_id}/city-visits` | Link existing city visit |
| DELETE | `/trips/{trip_id}/city-visits/{visit_id}` | Remove link |
| GET | `/trips/{trip_id}/flights` | List linked flights |
| POST | `/trips/{trip_id}/flights` | Link existing flight |
| DELETE | `/trips/{trip_id}/flights/{flight_id}` | Remove link |

Trips organize independent records. Creating a link does not create a visit or flight; removing a link does not delete it. Date compatibility is a suggestion, not authorization to associate records automatically. A record can belong to multiple Trips.

### Statistics

All 14 endpoints use GET and unified authentication.

| Path | Projection |
| --- | --- |
| `/statistics/overview` | Main travel summary |
| `/statistics/timeline` | Annual activity |
| `/statistics/highlights` | Personal highlights |
| `/statistics/geography/coverage` | Geographic coverage |
| `/statistics/geography/rankings` | Visit rankings |
| `/statistics/geography/milestones` | Geographic milestones |
| `/statistics/geography/personal-details` | Residences and wishlist |
| `/statistics/aviation/overview` | Aviation summary |
| `/statistics/aviation/rankings` | Airports, airlines and routes |
| `/statistics/aviation/records` | Distance and duration records |
| `/statistics/aviation/activity` | Annual completed-flight activity |
| `/statistics/trips/overview` | Trip organization summary |
| `/statistics/trips/records` | Trip records |
| `/statistics/trips/insights` | Trip organization insights |

Statistics are derived projections, not additional travel records. Completed-flight metrics exclude planned flights; Trip metrics follow their own definitions. Association joins must not inflate global record counts. See [Statistics](../features/statistics.md) for metric definitions and current preference integration limitations.

### Account and preferences

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/account/me` | Personal account details |
| PATCH | `/account/me` | Update identity fields |
| POST | `/account/me/change-password` | Change password and revoke other sessions |
| DELETE | `/account/me` | Permanently delete account |
| GET | `/account/preferences` | Effective preferences |
| PATCH | `/account/preferences` | Update preferences |
| GET | `/account/continent-assignments` | Effective continent assignments |
| PUT | `/account/continent-assignments/{country_code}` | Set assignment |
| DELETE | `/account/continent-assignments/{country_code}` | Restore default assignment |

Account details include `id`, `username`, `display_name`, `email` and `is_admin`. Identity updates do not grant administrative privileges. Password changes and account deletion require the current password. Account deletion protects the last active administrator. Resetting a continent assignment returns the resulting assignment representation rather than an empty response.

### Personal data portability

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/account/export` | Download personal JSON export |
| POST | `/account/import/preview` | Validate and plan an import without writes |
| POST | `/account/import` | Confirm and execute import |

Export returns a versioned JSON attachment containing personal records, associations, preferences and the required catalog references. It excludes credentials, sessions and instance administration data. Portable record identities are distinct from the target server's internal identifiers.

Import accepts the original JSON document with `Content-Type: application/json`, identity content encoding and a maximum body size of 20 MiB. Both import operations accept `include_preferences`, defaulting to false. Execution requires the `X-Import-Preview-Token` header.

A successful preview response contains `can_import`, `has_changes`, `include_preferences`, nullable `summary`, `catalog_issues`, `conflicts`, `warnings` and nullable `preview_token`. A preview can return `200` even when import is blocked. The client must inspect `can_import`, not infer permission from HTTP success alone.

Execution recomputes the plan under a write transaction and rejects blocked or stale previews. The token binds the preview to the document, user, selected options and relevant target state; it is not an authentication credential. Successful execution returns a summary of the committed operation. Import is not an instance backup or restore mechanism.

See [Personal data export](../features/personal-data-export.md) and [Personal data import](../features/personal-data-import.md).

### Administration

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/admin/overview` | Application, database and aggregate diagnostics |
| GET | `/admin/settings` | Instance settings |
| PATCH | `/admin/settings` | Update instance settings |
| GET | `/admin/users` | Search and filter accounts |
| POST | `/admin/users` | Create account |
| PATCH | `/admin/users/{user_id}/status` | Change active status |
| PATCH | `/admin/users/{user_id}/admin-status` | Change administrator status |
| POST | `/admin/users/{user_id}/password-reset` | Reset password |
| POST | `/admin/users/{user_id}/sessions/revoke` | Revoke account sessions |

Administrative endpoints require administrator authorization. Sensitive writes also enforce account-state and last-active-administrator rules. Administration does not grant unrestricted access to other users' travel history. See [Administration](../features/administration.md).

## JSON contracts and partial updates

Pydantic schemas define accepted fields, normalization, constraints and response serialization. Many write schemas explicitly forbid extra fields. This is a schema-specific property, not a blanket guarantee for every request model.

Collection envelopes vary by endpoint. Paginated catalog responses include `items`, `total`, `limit` and `offset`; city search also returns `sort`. Other collections may contain only items and a total, or feature-specific fields.

PATCH operations distinguish omitted fields from explicit nulls. Several services use `model_dump(exclude_unset=True)` and schemas use `model_fields_set` to preserve this distinction. For example, account updates permit clearing email or display name but reject an explicitly null username. Some schemas reject empty updates. Required fields, nullable fields and confirmation fields must be interpreted according to the particular schema.

Dates with month or year precision use canonical date values together with explicit precision. The canonical day is a storage representation, not a claim that the event happened on that exact day. Flight timing projections are derived separately from recorded local dates and times.

## Search and pagination

| Collection | Filters | Default limit |
| --- | --- | --- |
| `/cities` | `q`, `country_code`, `sort` | 20 |
| `/airports` | `q`, `country_code`, `scheduled_only` | 20 |
| `/airlines` | `q` | 20 |
| `/flights` | `status` | 20 |
| `/admin/users` | `search`, `is_active`, `is_admin` | 25 |

These endpoints accept `limit` from 1 to 100 and `offset` of at least zero, defaulting to zero. City and airport searches require a nonblank query or country filter; airline browsing permits omission of `q` but rejects a supplied blank query. City sorting accepts `population` (default) or `name`. Airport `scheduled_only` defaults to false. Catalog queries are trimmed, and country filters are normalized to uppercase. Search text is limited to 200 characters on the catalog and administrator search endpoints above.

Offset pagination does not guarantee a stable snapshot across requests when records change. Client page sizes may differ from server defaults.

## Responses, conflicts and retries

| Status | Meaning in the API |
| --- | --- |
| 200 | Successful read or operation returning data |
| 201 | Creation where declared |
| 204 | Successful operation without response body |
| 400 | Invalid operation input, such as incorrect current password or malformed import token |
| 401 | Authentication missing or invalid |
| 403 | Permission, registration policy or origin rejection |
| 404 | Unknown or inaccessible resource |
| 409 | Conflict, blocked operation or stale confirmation |
| 413 | Import body exceeds allowed size |
| 415 | Unsupported import media type or encoding |
| 422 | Schema validation or invalid domain values |
| 500 | Internal failure, including handled integrity failures |
| 503 | Unavailable service or required configuration |

These are not universal per-route guarantees. FastAPI validation responses, string-valued `detail` errors and structured domain conflicts coexist. Sensitive registration and account-security routes sanitize validation errors to avoid returning submitted secrets, raw input or validator context. Their validation responses use `Cache-Control: no-store`. Account, portability and administration endpoints also use no-store where declared; this is not a global cache policy for every route.

### Explicit confirmation

City-country date expansion can return `409` with `COUNTRY_VISIT_DATE_EXPANSION_REQUIRED`, the country visit identifier, and current and proposed date states. Stale confirmation is a separate conflict. Residence overlap responses use `RESIDENCE_PERIOD_OVERLAP` with requested state, overlaps and expected target, and `RESIDENCE_OVERLAP_CONFIRMATION_STALE` when confirmation no longer matches. Import similarly distinguishes blocked execution from an outdated preview.

Clients should present the conflict to the user, preserve the relevant state and submit the required confirmation only after approval. They must not treat every `409` as permission to retry automatically. The server revalidates the operation before applying changes.

### Repeated requests

Wishlist creation returns `201` if at least one requested destination is new and `200` if all already exist. Country-visit association creation likewise returns `200` for an existing link and `201` for a new one. These operations have specific duplicate-handling semantics; ordinary record creation must not be assumed idempotent. Removing an absent country-visit association can return `404`.

A network timeout does not establish that a write failed. Clients should reconcile the relevant state before repeating an uncertain operation. There is no general idempotency-key contract documented for record creation.

## Persistence and transaction boundaries

The request-scoped database dependency does not commit automatically. Services and repositories define the write boundary. Operations requiring consistent read-before-write decisions use explicit SQLite write transactions with `BEGIN IMMEDIATE`, or operation-specific transactional guards. A dedicated read transaction supports consistent personal export and import preview snapshots.

Clients neither control these transactions nor bypass domain checks. Import execution is atomic, but separate HTTP requests are not a single transaction. Creating a record and subsequently linking it to a Trip are separate operations; a failed link does not undo a successful record creation.

See [Database architecture](database.md) and [Backend architecture](backend.md).

## Flutter integration

The shared Dio client uses the configured server's `/api/v1/` base URL, `Accept: application/json`, a 10-second connection timeout and 15-second send and receive timeouts. Import requests use longer operation-specific timeouts.

Production Web uses the browser origin and Nginx API proxy. Native clients use the configured server origin. The authentication interceptor restricts credential attachment to the configured API origin and path. Native authentication can refresh and retry an eligible replayable request once; Web authentication does not use native refresh. Session-generation checks prevent stale requests from affecting a replacement session.

The shared error mapper handles common transport and HTTP failures. Structured domain conflicts require feature-specific handling; the generic mapper does not classify every `409` as a conflict. The API remains responsible for authorization regardless of client navigation or Cubit state.

## Contract maintenance

Review route declarations, schemas, service rules, tests and Flutter consumers together when changing a contract. Generated OpenAPI is useful for inspecting paths and schemas, but does not replace behavioral tests, especially for dynamic success statuses, ownership, transaction boundaries and structured conflicts. The unified authentication dependency also parses Authorization directly, so generated security metadata should not be assumed to describe every runtime authentication path.

Keep breaking changes deliberate, coordinate client and server releases, and test compatibility before introducing a release policy. Avoid maintaining a separate handwritten OpenAPI specification that can drift from the implementation.

## Related documentation

- [Architecture overview](overview.md)
- [Domain model](domain-model.md)
- [Frontend architecture](frontend.md)
- [Authentication architecture](authentication.md)
- [Security](security.md)
- [Feature documentation](../README.md)
- [Testing](../development/testing.md)
