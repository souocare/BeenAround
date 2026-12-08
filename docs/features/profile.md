# Profile

> **Status:** Profile, account management, session management, preferences, administration, personal JSON import and export, and account deletion are implemented. Some preferences are not yet applied throughout the application.

## Overview

Profile is one of BeenAround's five main navigation destinations. It presents the authenticated user's identity and a summary of their travel history, and provides access to account settings, security, preferences, personal data management and application information.

Profile coordinates these features rather than implementing their business rules. Authentication, account operations, sessions, preferences, administration, statistics and legal documents retain their own feature boundaries.

## Current functionality

| Section | Current behavior |
| --- | --- |
| Identity | Display name, username, initials avatar and administrator badge where applicable. |
| Statistics | Explored countries, explored cities and total Trips. |
| Account | Personal Information. |
| Security | Change Password and Active Sessions. |
| Preferences | Language, Distance Unit, Country Count and Map Preferences. Language and Map Preferences are not editable here. |
| Appearance | Dark, Light and System modes. |
| Data | Export My Data, Import My Data and Delete Account. |
| Administration | User Management, Server Overview and Instance Settings; visible to administrators only. |
| About | Application information, Privacy Policy, Terms of Use, and Licenses & Attributions. |
| Sign out | Delegates logout to the authentication flow. |

## Navigation and layout

`AuthenticatedAppShell` renders `ProfilePage` when `AppDestination.profile` is selected:

```dart
AppDestination.profile => ProfilePage(
  user: widget.user,
  onLogout: widget.onLogout,
),
```

The shell owns the main navigation. Native iOS uses adaptive bottom navigation below the desktop breakpoint; other narrow layouts use Material `NavigationBar`. Desktop layouts use a top `AppBar` with destination buttons.

Profile uses a `SingleChildScrollView` with 20 logical pixels of horizontal padding, 32 of vertical padding and a centered content width limited to 720 logical pixels. Settings are organized through `ProfileSettingsGroup` and `ProfileSettingsTile`.

Selecting another destination replaces the visible page without signing the user out. Profile does not maintain an independent persistent navigation stack.

## Identity display

`ProfileHeader` receives the `AuthenticatedUser` supplied by the shell. It displays `effectiveDisplayName`, the username prefixed with `@`, and an administrator badge when `user.isAdmin` is true.

The effective display name falls back to the username when the display name is absent or blank. The avatar uses the first character of a single-word name or the first characters of the first and last words of a multi-word name, converted to uppercase. An empty name produces `?`.

Profile does not fetch identity independently or support uploaded profile images. Editing account details is delegated to Personal Information. Authentication remains responsible for the authenticated identity supplied to the shell.

## Personal travel statistics

`ProfileStatisticsCubit` calls `StatisticsRepository.getOverview()`, which uses `GET /api/v1/statistics/overview`. There is no separate Profile statistics endpoint.

| Label | Source |
| --- | --- |
| Countries | `overview.summary.countries` |
| Cities | `overview.summary.cities` |
| Trips | `overview.summary.trips` |

Countries and cities represent distinct explored destinations, including eligible residences. Trips include all user-owned Trips, not just completed journeys. Profile does not recalculate these values or count Trip associations as additional travel records.

The summary uses a centered `Wrap` so that metrics can flow onto additional lines on narrow screens. See [Statistics](statistics.md) for calculation rules and API contracts.

### Loading and refresh

`ProfilePage` creates a page-scoped `ProfileStatisticsCubit` and starts loading immediately. Its state distinguishes `initial`, `loading`, `success` and `failure`. Initial and loading states display a compact progress indicator; failure displays a message and Retry action. Zero counts are displayed only after a successful response.

Each load increments `_loadGeneration`. A response is ignored if the Cubit has closed or a newer load has started. This prevents an older request from replacing a newer result. Loading and failure currently replace the previous summary rather than retaining it.

## Account and security

Personal Information, Change Password and Active Sessions open their respective workflows through `openPersonalInformation`, `openChangePassword` and `openActiveSessions`.

Profile does not edit account fields, validate passwords, revoke sessions or manipulate credentials directly. These responsibilities belong to the account, sessions and authentication features. See [Authentication](authentication.md) for the shared authentication model.

## Preferences and appearance

`ProfilePreferencesSection` reads authenticated preferences through `PreferencesCubit` and `PreferencesState`. It does not create a separate preference store.

| Setting | Behavior |
| --- | --- |
| Language | Displays English without a language selector. |
| Distance Unit | Offers Kilometers and Miles through `AdaptiveSettingsDropdown`. |
| Country Count | Opens the country counting and continent assignment settings. |
| Map Preferences | Displays a non-interactive settings tile. |
| Appearance | Offers Dark, Light and System through `ThemeOption`. |

Appearance changes call `PreferencesCubit.updateAppearance()`; distance changes call `updateDistanceUnit()`. The selected values reflect server-confirmed preferences. The appearance mapper converts the stored appearance preference to Flutter's `ThemeMode`.

The application still owns the effective theme through its root `ThemeCubit` and `MaterialApp`. Authenticated appearance changes go through `PreferencesCubit`, not a direct Profile call to `ThemeCubit`.

When preferences are unavailable, the section shows loading or a retryable failure. Appearance and distance controls are editable only when the preference phase is ready and no save is in progress. A save displays progress, and a failed save displays an error without replacing the previously confirmed selection.

Persisting a preference does not imply that every feature consumes it. Statistics currently displays distances in kilometres and uses the complete geographic catalog and its default continent assignments. See [Statistics](statistics.md).

## Personal data management

The Data group opens the personal export, import and account deletion workflows through `openPersonalExport`, `openPersonalImport` and `openDeleteAccount`. Export and import concern personal travel data; they are not instance-wide database backup or restore operations. Account deletion is a separate destructive operation, visually identified as such.

### Synchronization after import

`ProfilePage._openPersonalImport()` captures the authenticated user ID, authentication session generation and relevant Cubits before opening the import workflow.

After the workflow returns, Profile refreshes data only if the result indicates that data may have changed, the context is still mounted, the authentication Cubit is open, the session generation is unchanged, and the same user remains authenticated.

The following operations then run concurrently through `Future.wait`, skipping closed Cubits:

- `ExploreCubit.refresh()`
- `PreferencesCubit.loadPreferences(force: true)`
- `ProfileStatisticsCubit.load()`

The session checks prevent a completed workflow from initiating refreshes for a different authenticated session. This is a targeted refresh of these three components, not a global cache invalidation mechanism.

## Administration

The Administration group is rendered only when `user.isAdmin` is true. It opens User Management, Server Overview and Instance Settings through navigation helpers owned by the administration feature.

The visibility check is a presentation rule, not an authorization boundary. Administrative operations must be authorized by the backend. Administrator status must not imply unrestricted access to other users' private travel histories.

## About and legal information

The About group provides access to About BeenAround, Privacy Policy, Terms of Use, and Licenses & Attributions. Legal documents are opened through the legal feature rather than embedded in Profile.

`AboutBeenAroundPage` is a separate scrollable page with a maximum content width of 560 logical pixels. It uses the shared `BeenAroundWordmark` and displays application metadata, server metadata and project resources.

| Information | Source |
| --- | --- |
| App Version and Build Number | `PackageInfo.fromPlatform()` |
| Server Version and API Version | `PublicInstanceRepository.getInfo()` |
| License | MIT License label |
| Project resources | Source code, issue reporting and maintainer contact links. |

Application and server metadata are loaded independently when the page is initialized. Each displays a loading or unavailable fallback when its data is absent. Project links use `url_launcher` with external application mode; a failed launch displays a snackbar if the page remains mounted.

## Signing out

Profile delegates sign-out to the callback provided by the application shell. The action is an outlined button labelled Sign Out, styled using the error color.

The authentication flow owns session revocation, credential cleanup and the transition out of the authenticated interface. Profile does not access tokens or secure storage directly. Signing out must not delete travel history or reset the instance.

## Frontend architecture

The Profile feature is located under `frontend/lib/features/profile/`.

| Component | Responsibility |
| --- | --- |
| `presentation/pages/profile_page.dart` | Page composition, feature navigation and post-import refresh coordination. |
| `presentation/pages/about_beenaround_page.dart` | Application and server information. |
| `presentation/widgets/profile_header.dart` | Identity and administrator badge. |
| `presentation/widgets/profile_statistics.dart` | Travel summary and its loading and failure states. |
| `presentation/widgets/profile_preferences_section.dart` | Authenticated preference controls. |
| `presentation/widgets/profile_settings_group.dart` | Settings grouping. |
| `presentation/widgets/profile_settings_tile.dart` | Settings actions and disabled or destructive presentation. |
| `presentation/widgets/theme_option.dart` | Appearance selection. |
| `application/profile_statistics_cubit.dart` | Summary loading and stale-response protection. |
| `application/profile_statistics_state.dart` | Summary state and values. |

Profile depends on the existing feature interfaces and navigation helpers under `auth`, `account`, `sessions`, `preferences`, `administration`, `statistics`, `explore` and `legal`. It does not introduce its own persistence model or general-purpose Profile API.

## Security and privacy

Profile operates within an authenticated session. Travel statistics use the existing authenticated Statistics API. Account, preference, session and data-management operations retain the authorization and validation rules of their respective backend features.

Personal exports must remain scoped to the requesting user and exclude credentials and server secrets. Logout, personal account deletion and instance administration are distinct operations. Profile does not expose public profiles or social sharing controls.

See [Security Architecture](../architecture/security.md) and [Authentication Architecture](../architecture/authentication.md).

## Accessibility and error handling

Profile uses shared theme colors, visible settings labels, scrollable content and width constraints. The distance selector supplies a semantic label. Loading and error states for statistics and preferences are local to their sections, allowing unrelated settings to remain accessible.

Regression testing should cover narrow layouts, long identity text, large text scales, keyboard navigation, focus order and screen-reader behavior. These are testing requirements rather than claims of accessibility certification.

## Testing

Profile-specific tests are located under `frontend/test/features/profile/`.

| Test file | Coverage |
| --- | --- |
| `application/profile_statistics_cubit_test.dart` | Initial state, successful loading, failure, stale responses and responses after closure. |
| `presentation/pages/profile_page_test.dart` | Settings groups, administrator visibility, appearance and distance changes, logout callback and repository-backed statistics. |
| `presentation/widgets/profile_header_test.dart` | Identity display, username fallback, initials and administrator badge. |
| `presentation/widgets/profile_preferences_section_test.dart` | Loading, retry, confirmed values, save progress, failed updates, disabled distance control and English-only language display. |
| `presentation/widgets/profile_settings_components_test.dart` | Group rendering, enabled actions, disabled navigation indicators and destructive tiles. |
| `presentation/widgets/profile_statistics_test.dart` | Real summary values and retry after failure. |

Authentication, import, administration and other delegated workflows require their own feature-level tests. Profile tests do not replace backend authorization or data-isolation tests.

## Known limitations

- Language selection and Map Preferences are not interactive.
- Distance and geographic counting preferences are not yet applied to Statistics.
- Profile statistics do not retain previously loaded values during loading or failure.
- Uploaded avatars, public profiles, social features and shared Trips are outside the current Profile implementation.

## Implementation references

- `frontend/lib/app/shell/authenticated_app_shell.dart`
- `frontend/lib/app/app.dart`
- `frontend/lib/app/theme/theme_cubit.dart`
- `frontend/lib/features/auth/domain/authenticated_user.dart`
- `frontend/lib/features/auth/data/public_instance_repository.dart`
- `frontend/lib/features/profile/`
- `frontend/lib/features/preferences/`
- `frontend/lib/features/statistics/domain/statistics_repository.dart`

Related documentation:

- [Frontend Architecture](../architecture/frontend.md)
- [Authentication](authentication.md)
- [Authentication Architecture](../architecture/authentication.md)
- [Security Architecture](../architecture/security.md)
- [Statistics](statistics.md)

## Diagrams

Profile settings ownership and post-import refresh coordination are candidates for future Draw.io diagrams.
