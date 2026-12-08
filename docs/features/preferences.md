# Preferences

> **Status:** Account preferences, authenticated appearance synchronization and geographic preference management are implemented (M9.4 and M9.5). Application-wide distance conversion and geographic counting integration remain deferred.

## Overview

Preferences belong to an authenticated account rather than a device or Trip. Profile provides appearance and distance settings, along with a dedicated Country Count page. The backend stores the selected values and returns the effective configuration even when the user has never saved a preference.

Changing preferences does not modify visits, residences, flights, wishlists or Trip associations. Geographic preferences describe how travel history should eventually be interpreted, not which records the user owns.

## Supported preferences

| Field | Supported API values | Default | Current behavior |
| --- | --- | --- | --- |
| `appearance` | `dark`, `light`, `system` | `dark` | Controls authenticated application appearance. |
| `language` | `en` | `en` | English only; no language selector. |
| `distance_unit` | `km`, `mi` | `km` | Stored selection; shared formatter available but not used by application distance displays. |
| `country_counting_system` | `un195`, `un197`, `all_territories` | `un195` | Stored counting convention; not yet applied to geographic calculations. |

Map Preferences is currently a non-interactive setting. Additional localization and map customization are outside the implemented scope.

## Persistence and ownership

`UserPreferences` maps to `user_preferences`. Its `user_id` is both the primary key and a foreign key to `users.id`, with cascading deletion. All four preference columns are non-nullable string-backed enums with database constraints and defaults.

`UserPreferencesService.get_preferences()` returns `DEFAULT_PREFERENCES` when no row exists. Reading preferences does not initialize a row or commit a transaction.

A non-empty update uses `UserPreferencesRepository.apply_patch()`. The repository constructs an SQLite insert with defaults for omitted fields and uses `ON CONFLICT DO UPDATE` on `user_id`, updating only the submitted fields. Concurrent first-time patches therefore do not create duplicate rows or overwrite unrelated preference fields with defaults. An empty patch is a read-only operation.

The repository does not commit. The service commits successful updates, rolls back exceptions and returns the effective persisted values. The same repository can participate in other caller-owned transactions, including personal data import.

## REST API

All endpoints below are relative to `/api/v1/account`. They require authentication, derive ownership from `CurrentApiUser`, and return `Cache-Control: no-store` on successful responses. No user identifier is accepted as an ownership selector.

| Method | Path | Response |
| --- | --- | --- |
| GET | `/preferences` | Complete effective preferences. |
| PATCH | `/preferences` | Complete preferences after applying a partial update. |
| GET | `/continent-assignments` | Object containing an `items` array of configurable countries. |
| PUT | `/continent-assignments/{country_code}` | Effective assignment after updating one country. |
| DELETE | `/continent-assignments/{country_code}` | Effective assignment restored to its catalog default. |

### Preference updates

`UserPreferencesUpdateRequest` rejects unknown fields, unsupported enum values and explicit nulls. Omitted fields remain unchanged. An empty JSON object is valid.

Example PATCH body:

```json
{
  "appearance": "system",
  "distance_unit": "mi"
}
```

Example response for a previously unconfigured account:

```json
{
  "appearance": "system",
  "language": "en",
  "distance_unit": "mi",
  "country_counting_system": "un195"
}
```

The client consumes the complete response rather than reconstructing the new state from its submitted patch.

## Country counting

Country Count offers three conventions:

| UI label | API value | Intended interpretation |
| --- | --- | --- |
| UN (195) | `un195` | 193 UN member states and two observer states. |
| UN + Kosovo + Taiwan | `un197` | UN195 plus Kosovo and Taiwan. |
| UN + All Territories | `all_territories` | All supported countries and territories in the geographic catalog. |

These are selectable conventions, not implemented counting algorithms. Explore, Map and Statistics continue to use their existing geographic rules. The selected convention does not filter records, change coverage denominators or alter the visited-country count.

The M9.5 catalog baseline contained 249 entries and did not include Kosovo (`XK`). Catalog support and effective membership rules must be verified before integrating UN197 into calculations. Selecting UN197 does not create a catalog entry.

## Continent assignments

The shared country catalog provides the default continent. Users can choose an alternative for countries covered by `CONTINENT_ASSIGNMENT_OPTIONS` in `app/services/continent_assignment_policy.py`.

| Code | Country | Allowed continents |
| --- | --- | --- |
| AM | Armenia | Asia, Europe |
| AZ | Azerbaijan | Asia, Europe |
| CY | Cyprus | Asia, Europe |
| EG | Egypt | Africa, Asia |
| GE | Georgia | Asia, Europe |
| KZ | Kazakhstan | Asia, Europe |
| RU | Russia | Asia, Europe |
| TR | Türkiye | Asia, Europe |

The policy is immutable and authoritative. The frontend receives the permitted options from the API rather than maintaining a second geographic policy.

### Storage and effective values

`UserContinentOverride` maps to `user_continent_overrides`, with composite primary key `(user_id, country_code)`. The user foreign key cascades on deletion; the country foreign key restricts deletion. The continent is a non-null string. Allowed values are enforced by the application policy rather than a per-country database constraint.

Only assignments differing from the catalog default need an override row. Setting the default removes an existing override. DELETE restores the default and is idempotent. Repository upserts use SQLite conflict handling on the composite key; deletes and reads are scoped to the user. The service owns commit and rollback for these account operations.

`UserContinentAssignmentsService` loads all configurable catalog countries ordered by name and combines them with the user's overrides. Missing catalog countries, invalid catalog defaults and invalid persisted overrides are treated as catalog consistency errors rather than silently substituted values.

### Assignment contract

Each item includes `country_code`, `country_name`, `default_continent`, `effective_continent`, `allowed_continents` and `is_overridden`. Allowed continents are sorted. The effective value is the override when it differs from the default, otherwise the catalog value.

A PUT request contains only the requested continent:

```json
{
  "continent": "Europe"
}
```

Unknown or non-configurable country codes return HTTP 404. Disallowed continent values return HTTP 422. The request schema also rejects unknown fields and empty continent strings.

Neither setting nor resetting an override changes `Country.continent`. Overrides are not yet used by continent-based aggregations, maps or geographic statistics. Airport transit and visit registration rules remain independent of these preferences.

## Flutter architecture

The feature is organized under `lib/features/preferences/`:

| Layer | Components |
| --- | --- |
| Domain | `UserPreferences`, preference enums, `ContinentAssignment`, repository interfaces and typed failures. |
| Data | `ApiPreferencesRepository`, `ApiContinentAssignmentsRepository`. |
| Application | `PreferencesCubit`, `ContinentAssignmentsCubit` and their states. |
| Presentation | Appearance mapper, Country Count navigation, page and settings sections. |

`UserPreferences` is an immutable value object with equality, `copyWith` and JSON parsing. The Dart enum `allTerritories` explicitly maps to `all_territories` on the wire. Missing or unsupported preference values are rejected rather than silently defaulted.

The repositories use the shared authenticated `ApiClient`. They serialize only supplied preference fields and parse server-confirmed responses. HTTP 401 maps to unauthorized, 422 to validation, and 503 or a missing HTTP response to unavailable. The continent repository additionally maps 404 to not found. Malformed responses and other HTTP failures map to unexpected failures; `StateError` is allowed to propagate from the repositories.

### Preferences lifecycle

The authenticated gateway creates `PreferencesCubit` eagerly and starts loading preferences. The Cubit is shared across Profile and Country Count.

Its state distinguishes initial, loading, ready and failure phases. The last confirmed preferences, load failure, saving flag and action failure are represented separately. Updates require ready state and valid authentication. Unchanged values do not produce requests. Concurrent operations are blocked, except that a forced reload can supersede an earlier read without interrupting an active save.

During a save, the previous confirmed values remain visible. Success replaces them with the complete server response; failure retains them and exposes an action error. A failed reload may retain previously confirmed values while entering the failure phase.

Both preference Cubits track authentication session generation, request generation and user identity. Authentication changes clear their state and invalidate pending requests, including a new login by the same user. Responses are applied only if the Cubit remains open and the captured generations and user identity still match. Closing the Cubit invalidates outstanding operations and cancels its authentication subscription.

### Appearance synchronization

`ThemeCubit` in `lib/app/theme/` separates device-local appearance from authenticated appearance. Its initial local mode is dark. Local initialization and persistence are independent of account preferences; local saves are serialized, and failures retain the selected in-memory mode.

The authenticated gateway listens for changes to confirmed appearance and maps them to Flutter `ThemeMode.dark`, `ThemeMode.light` or `ThemeMode.system`. Authenticated appearance takes precedence over local appearance without writing to local storage. Account changes must go through `PreferencesCubit`, not `ThemeCubit.setThemeMode()`.

Each authenticated widget session has a unique theme owner. On disposal, the gateway clears the authenticated theme only if its owner still matches. This prevents an older session from clearing a newer session's theme and restores the local mode when the authenticated theme is removed.

### Country Count workflow

Profile opens Country Count through `openCountryCount()`. Navigation requires authentication and captures the session generation. The route reuses the existing `PreferencesCubit` and creates a page-scoped `ContinentAssignmentsCubit`, which loads assignments immediately. A route listener removes the page on logout or a change of authentication generation.

The counting system and continent assignment sections load and save independently. The counting dropdown is editable only when preferences are ready and no preference save is active. The continent section displays country flags, names and server-provided choices. All continent dropdowns are disabled during an assignment mutation, with progress shown beside the affected country.

`ContinentAssignmentsCubit` skips unchanged selections and redundant resets. It retains the previous list during saves and failures, replaces only the affected item after success, and rejects a response referring to a different country. Assignment lists are exposed as unmodifiable collections.

The UI provides loading, retry, empty and save-error states as appropriate. There is no separate reset button: selecting the catalog default through the dropdown removes the override. The repository and Cubit also support explicit reset operations.

## Distance formatting

`lib/core/formatting/distance_formatter.dart` defines `DistanceFormatter` for canonical kilometer values. Miles are calculated by dividing by `1.609344`. The formatter accepts finite, non-negative distances and zero to six decimal places (default zero), using English thousands separators, a decimal point and the requested unit suffix.

Formatting is a presentation operation. Stored distances and backend calculations are not converted when a user changes units. The formatter currently has tests but no application call sites outside its definition. Existing distance displays therefore do not yet follow the stored unit preference.

## Personal data portability

Personal JSON export and import include preferences and continent overrides. Import uses the shared continent assignment policy for validation. These settings remain separate from travel records and follow the personal data workflow's transaction and conflict rules.

After an import that may have changed data, Profile requests a forced preference reload for the same authenticated session. This allows imported appearance to reach the theme listener without changing the local device preference. See [Profile](profile.md) for the session guards around post-import refresh.

## Testing

Backend tests are located under `backend/tests/`:

- `test_user_preferences.py`: defaults without writes, partial updates, concurrent first patches, persistence, isolation and cascading deletion.
- `test_preferences_schemas.py`, `test_country_counting_system.py`, `test_country_counting_migration.py`: validation, supported values and preservation of existing preferences during migration.
- `test_continent_assignment_policy.py`, `test_continent_assignments_schemas.py`, `test_continent_assignments_routes.py`: policy consistency, contracts and route registration.
- `test_user_continent_override_model.py`, `test_user_continent_override_repository.py`, `test_user_continent_assignments_service.py`: constraints, upserts, transaction ownership, isolation, default restoration and catalog preservation.

Frontend tests under `frontend/test/features/preferences/` cover domain parsing, repository serialization and error mapping, Cubit state transitions, stale responses, concurrent operation guards, appearance mapping, Country Count navigation and settings widgets. `frontend/test/core/formatting/distance_formatter_test.dart` covers conversion, formatting and invalid inputs.

Run the relevant suites from their respective directories:

```bash
pytest tests/test_user_preferences.py tests/test_preferences_schemas.py tests/test_country_counting_system.py tests/test_country_counting_migration.py tests/test_continent_assignment_policy.py tests/test_continent_assignments_schemas.py tests/test_continent_assignments_routes.py tests/test_user_continent_override_model.py tests/test_user_continent_override_repository.py tests/test_user_continent_assignments_service.py
```

```bash
flutter test test/features/preferences test/core/formatting/distance_formatter_test.dart
```

## Remaining work

- Apply distance formatting consistently to existing distance displays.
- Define effective country membership and denominator rules for each counting convention, including any required catalog changes.
- Integrate effective continent assignments into geographic grouping and aggregation without mutating shared catalog data.
- Keep Explore, Map and Statistics consistent when geographic preferences change.
- Add localization and map settings when their behavior is defined.

## Related documentation

- [Profile](profile.md)
- [Account Management](account-management.md)
- [Authentication](authentication.md)
- [Statistics](statistics.md)
