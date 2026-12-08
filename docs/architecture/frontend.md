# Frontend architecture

BeenAround uses Flutter for Web, iOS and Android. The frontend manages interaction, presentation and application state; FastAPI remains authoritative for persistent travel records, authorization and business rules. Local reference data supports native city search without making the device an independent source of personal travel history.

## Technology

| Concern | Implementation |
| --- | --- |
| UI | Flutter, Dart, Material 3 and adaptive platform components |
| State management | `flutter_bloc`, primarily Cubits |
| HTTP | Dio |
| Local configuration | `SharedPreferencesAsync` |
| Native credentials | `flutter_secure_storage` |
| Native city catalog | `sqlite3` |
| Maps | MapLibre |
| Personal data delivery | `share_plus`, browser APIs and `file_picker` |
| Legal documents | Bundled Markdown, `flutter_markdown_plus` and `url_launcher` |
| Quality checks | Dart formatting, Flutter analysis and automated tests |

Dependencies and bundled assets are declared in `pubspec.yaml`. The Docker Web build uses the committed dependency lockfile. See [Docker deployment](../deployment/docker.md).

## Project layout

```text
lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── bootstrap/
│   ├── shell/
│   ├── theme/
│   └── widgets/
├── core/
│   ├── config/
│   ├── formatting/
│   ├── models/
│   ├── network/
│   ├── presentation/
│   └── widgets/
└── features/
    ├── account/
    ├── administration/
    ├── auth/
    ├── explore/
    ├── flights/
    ├── geography/
    ├── legal/
    ├── map/
    ├── preferences/
    ├── profile/
    ├── residences/
    ├── server_setup/
    ├── sessions/
    ├── statistics/
    ├── trips/
    └── wishlist/
```

`app/` owns application composition, startup, navigation and visual identity. `core/` contains infrastructure and reusable models, formatters and controls. Feature modules contain the application state, data access, domain-facing models and presentation needed by their respective workflows.

Not every feature requires all four layers. Profile, for example, composes functionality supplied by other features rather than maintaining a second account repository. Geography supplies reusable reference data to multiple destinations. Avoid introducing empty layers solely to make directory structures uniform.

## Startup and server selection

`main()` initializes Flutter bindings and runs `BeenAroundApp`. The root widget creates a `SharedPreferencesAsync` instance, `LocalServerConfigRepository`, `ThemeCubit` and `AppBootstrapCubit`. It owns both Cubits and closes them on disposal. A `BlocBuilder` applies the effective theme to `MaterialApp`.

Bootstrap proceeds as follows:

1. Resolve the server configuration. Web uses `ServerConfig.forWeb()`; native clients load the saved server origin.
2. If no native configuration exists, present server setup.
3. Probe the configured server through `ServerProbe`.
4. Present first-run administrator setup, authentication, or an unavailable/incompatible server screen according to the result.

The probe checks `/api/v1/health` and `/api/v1/setup/status`, including the expected response fields. It is not semantic version negotiation or a complete database readiness check.

Web normally uses the browser origin. A debug build can use the `BEENAROUND_API_URL` override. Native clients can configure a different server through the setup flow. The selected origin is persisted under `beenaround.server_url`; it is not a credential.

`AppBootstrapCubit` uses a request generation and `isClosed` checks to discard obsolete asynchronous results. Retry and successful server connection restart initialization. Creating the first administrator advances to authentication without automatically logging that administrator in. Failed connectivity checks preserve the saved configuration.

## Authentication and dependency composition

`AuthenticationGateway` is keyed by the configured server URL. It owns the server-specific `ApiClient`, `AuthCubit`, login and session repositories, public instance repository and registration repository. An optional dependency factory permits controlled environments to substitute authentication dependencies.

The gateway configures the authentication interceptor once and starts session restoration. Its state determines whether the user sees loading, login/registration, an authenticated session or a recoverable session-restoration error. On disposal it closes the AuthCubit and force-closes Dio.

The authenticated subtree is keyed by `(user.id, sessionGeneration)`. A new authenticated session therefore receives fresh feature state even when the same account signs in again. The HTTP client belongs to the gateway rather than an individual authenticated subtree.

### Authenticated session scope

`_AuthenticatedSession` supplies dependencies through `MultiRepositoryProvider`. These include country and city references, visits, residences, wishlist, Trips and associations, flights and aviation catalogs, statistics, account management, import/export, active sessions, continent assignments and administration.

The administration interfaces for overview, user management, user actions and instance settings share one `ApiAdministrationRepository`. Their presence in the dependency tree does not confer administrative authorization; the backend enforces access.

`MultiBlocProvider` supplies two shared feature Cubits:

- `PreferencesCubit` is created eagerly and loads the authenticated user's preferences.
- `ExploreCubit` is created through the normal lazy provider lifecycle and loads country data when instantiated.

Other feature state is composed within its relevant screen or workflow. The session owns a `LazyCityRepository` and closes it on disposal. The public instance repository is reused from the gateway.

Session-scoped state must not survive an account or session-generation change. Operations that complete asynchronously should check their relevant lifecycle and identity before updating state. A widget key alone does not cancel every outstanding request.

See [Authentication architecture](authentication.md) and [Security](security.md) for credential handling and authorization.

## Networking and data access

`ApiClient` creates or accepts a Dio instance and configures the following defaults:

| Option | Value |
| --- | --- |
| Base URL | Selected server origin with `/api/v1/` |
| Connect timeout | 10 seconds |
| Receive timeout | 15 seconds |
| Send timeout | 15 seconds |
| Accept | `application/json` |

Individual operations may override timeouts; personal data import allows longer preview and execution requests. Repositories construct requests, decode responses and translate data into typed models. Widgets should not depend directly on Dio exceptions.

The shared error mapper distinguishes connectivity, timeouts, unauthorized and forbidden responses, missing resources, validation errors and server failures. Feature-specific conflicts require explicit handling; the generic mapper does not classify every HTTP 409 as a conflict.

Web uses a browser HTTP adapter with credentials enabled. Native clients use the native adapter. Web authentication relies on browser-managed session cookies; native authentication uses access and refresh credentials, with secure storage scoped to the server origin.

The interceptor restricts authentication handling to the configured API origin and path. Native protected requests may be refreshed and replayed once when the request body is replayable and the session is still current. Web unauthorized responses invalidate the current session rather than initiating native token refresh. Administrative forbidden responses can trigger identity revalidation. There is no general automatic retry policy for failed writes.

Keep transport logic separate from feature rules. A timeout does not establish whether a server-side write succeeded; workflows with uncertain outcomes should reconcile state before repeating an operation.

## Platform-specific infrastructure

Conditional imports select implementations for browser and native environments without spreading platform checks through domain models.

| Boundary | Native | Web |
| --- | --- | --- |
| City search | Local SQLite geography database | API city repository |
| HTTP transport | Native Dio adapter | Browser adapter |
| Personal export delivery | Temporary file and platform sharing | Browser download |
| Authentication | Access and refresh credentials | Session cookie |

The city repository factory returns a handle exposing the same `CityRepository` interface on both platforms. Native handles own the geography database; Web handles reuse the gateway's API client. `LazyCityRepository` defers opening the underlying repository until needed.

The local city catalog is reference data, not a local replica of visits or other personal records. Persisted city visits still use backend APIs and server-side reference validation. This architecture does not provide general offline editing or synchronization.

## State management

Cubits coordinate asynchronous loading, validation, saving and failure states. Widgets render those states and retain transient presentation concerns such as text input, selection and layout. Repositories provide data access behind feature interfaces where substitution or platform differences justify them.

A typical interaction follows this path:

```text
Widget → Cubit → Repository → ApiClient → FastAPI
Widget ← State ← Typed result or failure
```

Not every read needs a dedicated Cubit. Keep state ownership proportional to the workflow and avoid duplicating authoritative records in unrelated application state.

Preserve partial-date precision through form input, domain models and serialization. A month or year must not become an invented exact travel date. Client validation improves feedback but cannot replace backend checks.

Cross-feature changes require explicit coordination. Account identity updates synchronize with authentication state; successful personal import refreshes relevant Explore, preference and Profile statistics state within the current session. Do not assume a global reactive cache automatically invalidates every feature.

## Navigation and responsive layout

`AuthenticatedAppShell` exposes five destinations in this order: Explore, Trips, Map, Statistics and Profile. Local widget state holds the selected destination, initially Explore.

| Layout | Navigation |
| --- | --- |
| Width at least 800 logical pixels | Top AppBar with wordmark and destination buttons |
| Narrow native iOS | AdaptiveScaffold with native bottom navigation |
| Other narrow layouts, including Web | Material NavigationBar |

`AppBreakpoints.desktop` defines the 800-pixel threshold and is shared by the shell and Explore. It is not a universal maximum content width. Individual screens may impose their own content constraints.

Map omits the shell's SafeArea insets for edge-to-edge content. Other destinations retain them. The shell builds the selected page directly, with an optional Map builder for composition and testing. It does not use `go_router` or maintain an IndexedStack of all five pages. Do not assume that destination-local widget state persists across tab changes.

Feature navigation helpers organize secondary screens and dialogs. Profile is a dedicated feature page, not an inline placeholder in the shell.

## Appearance and visual identity

`AppTheme` defines Material 3 light and dark themes using centralized colors, spacing and radius tokens. `AppBrand`, `BeenAroundLogo` and `BeenAroundWordmark` provide the visual identity. Manrope is bundled for branding, particularly the wordmark; it is not the global application font.

Appearance has two scopes:

- Local appearance is stored under `appearance.theme_mode` and defaults to Dark. `ThemeCubit` loads it at startup and serializes local saves.
- Authenticated appearance comes from server-backed `PreferencesCubit`. It overrides local appearance in memory without replacing the device preference.

The authenticated session applies appearance through a `BlocListener` and identifies its theme ownership with a unique object. Disposal clears the override only when that owner still matches, preventing an old session from clearing a newer session's theme. Once the override is removed, the local appearance becomes effective again.

Authenticated appearance changes belong to `PreferencesCubit`, not the local theme setter. Other preferences are persisted, but their existence does not imply complete application-wide integration: distance units, country counting systems and continent assignments are not yet consistently applied to all relevant views. English remains the supported language.

Shared controls cover feedback states, confirmation dialogs, section headers, country flags, record actions and adaptive settings dropdowns. Prefer these components over feature-specific copies where their behavior fits.

## Feature responsibilities

| Feature | Responsibility |
| --- | --- |
| `auth` | Session restoration, login, registration and first-run setup |
| `server_setup` | Native server selection and connectivity |
| `explore` | Travel history, destination details and visit workflows |
| `geography` | Shared geographic references and city visit access |
| `flights` | Flight records, aviation references and route presentation |
| `residences` | Residence history and editing |
| `wishlist` | Global wishlist records |
| `trips` | Trip management and explicit record associations |
| `map` | Geographic projections, layers, search and selection |
| `statistics` | Derived geographical, aviation and Trip metrics |
| `profile` | Identity, personal summaries and settings navigation |
| `account` | Personal information, password changes, deletion and personal data transfer |
| `preferences` | Appearance, language, units, counting systems and continent assignments |
| `sessions` | Active session listing and revocation |
| `administration` | Server overview, user management and instance settings |
| `legal` | Bundled privacy, terms and attribution content |

Explore and Map distinguish catalog references from personal visits. Flights do not automatically register visited countries. Trips organize independent records through explicit associations. Map filters and Statistics selections are presentation state, not persistent travel records.

Feature-specific workflows and contracts are documented in the [feature documentation](../features/).

## Assets and external dependencies

The application bundles geographic assets, country geometry, legal Markdown, branding and the Manrope font with its license. Core map rendering uses local geographic assets rather than requiring an external tile service. Platform-specific delivery and navigation packages should remain behind narrow boundaries where practical.

The About and legal screens expose application information and relevant notices. Keep attribution and license assets aligned with distributed data and dependencies. See [Geographic data](../GEOGRAPHY_DATA.md) and [Privacy](../features/privacy.md).

## Testing and verification

The test tree covers application bootstrap, theme behavior, authenticated navigation, server configuration, network errors, credential handling and feature-specific models, repositories, Cubits and widgets. Map tests also cover geometry, projections, selection, camera behavior and responsive controls. Administration includes targeted contrast and semantics tests.

Use the appropriate boundary for each regression:

- Model tests for date precision, serialization and calculations.
- Repository tests for HTTP contracts and response decoding.
- Cubit tests for loading, failure, retry and stale asynchronous results.
- Widget tests for forms, dialogs, state rendering and adaptive navigation.
- Session and integration-oriented tests for identity changes, server isolation and representative workflows.

Run from the frontend directory:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Check narrow and wide layouts, both themes, native iOS controls and browser-specific behavior when relevant. Existing widget tests do not establish complete accessibility, real-device or end-to-end deployment coverage. The presence of integration-oriented tests under `test/` does not imply a separate device integration suite.

## Related documentation

- [Architecture overview](overview.md)
- [Backend architecture](backend.md)
- [Domain model](domain-model.md)
- [API design](api-design.md)
- [Authentication architecture](authentication.md)
- [Security](security.md)
- [Preferences](../features/preferences.md)
- [Profile](../features/profile.md)
- [Testing](../development/testing.md)

The frontend component diagram is planned under `docs/diagrams/structural/frontend-components.drawio`, with an SVG export for documentation.
