# BeenAround Implementation Status

> **Documentation reconciliation: 8 December 2026**
>
> Reference implementation snapshot: `068b538`. This is a documentation-based reconciliation with targeted source inspection, not a fresh full repository audit or release certification. Later commits and historical backlog findings require verification against the current checkout.

This document records implemented functionality, pending validation, intentionally deferred work and exploratory ideas. It follows the SofaWatch implementation-tracker format. The roadmap is not a fixed implementation commitment.

## Status Legend

- `[x]` Implemented within the documented scope
- `[ ]` Pending
- `[~]` In progress / partially implemented
- `[>]` Planned
- `[-]` Deferred
- `[?]` Exploratory / requires product or technical decision
- `[!]` Needs review or final validation

An implemented item is not necessarily production-ready. Historical findings marked `[!]` are not assertions that a defect has been reproduced today.

## Contents

- [1. Product Foundation](#1-product-foundation)
- [2. Backend Foundation](#2-backend-foundation)
- [3. Frontend Foundation](#3-frontend-foundation)
- [4. Design System](#4-design-system)
- [5. Navigation and Cross-feature Synchronization](#5-navigation-and-cross-feature-synchronization)
- [6. Geographic Domain and Business Rules](#6-geographic-domain-and-business-rules)
- [7. Country Catalog](#7-country-catalog)
- [8. City Catalog](#8-city-catalog)
- [9. Geographic Search and Destination Selection](#9-geographic-search-and-destination-selection)
- [10. Partial Dates and Temporal Validation](#10-partial-dates-and-temporal-validation)
- [11. Explore](#11-explore)
- [12. Country Visits](#12-country-visits)
- [13. City Visits](#13-city-visits)
- [14. Country and City Visit Associations](#14-country-and-city-visit-associations)
- [15. Residences](#15-residences)
- [16. Wishlist](#16-wishlist)
- [17. Airport Catalog](#17-airport-catalog)
- [18. Airline Catalog](#18-airline-catalog)
- [19. Flights](#19-flights)
- [20. Flight Timing and Time Zones](#20-flight-timing-and-time-zones)
- [21. Advanced Aviation and Flight Tracking](#21-advanced-aviation-and-flight-tracking)
- [22. Trips](#22-trips)
- [23. Trip Associations](#23-trip-associations)
- [24. Trip Suggestions and Date Compatibility](#24-trip-suggestions-and-date-compatibility)
- [25. Trip Timeline](#25-trip-timeline)
- [26. Trip Planning](#26-trip-planning)
- [27. Interactive Map](#27-interactive-map)
- [28. Map Search and Destination Interaction](#28-map-search-and-destination-interaction)
- [29. Map Aviation Layers](#29-map-aviation-layers)
- [30. Geography Statistics](#30-geography-statistics)
- [31. Aviation Statistics](#31-aviation-statistics)
- [32. Trip Statistics](#32-trip-statistics)
- [33. Profile](#33-profile)
- [34. User Preferences](#34-user-preferences)
- [35. Geographic Preferences and Continent Assignments](#35-geographic-preferences-and-continent-assignments)
- [36. Authentication and Multi-user](#36-authentication-and-multi-user)
- [37. Web Authentication](#37-web-authentication)
- [38. Native Authentication](#38-native-authentication)
- [39. Authentication Recovery](#39-authentication-recovery)
- [40. Session Management and Logout](#40-session-management-and-logout)
- [41. Initial Setup](#41-initial-setup)
- [42. Public Registration](#42-public-registration)
- [43. Account Management](#43-account-management)
- [44. Password Recovery](#44-password-recovery)
- [45. Account Deletion](#45-account-deletion)
- [46. Authentication Security and Abuse Prevention](#46-authentication-security-and-abuse-prevention)
- [47. User Administration](#47-user-administration)
- [48. Instance Administration and Diagnostics](#48-instance-administration-and-diagnostics)
- [49. Personal Data Export](#49-personal-data-export)
- [50. Personal Data Import](#50-personal-data-import)
- [51. External Data Import and Integrations](#51-external-data-import-and-integrations)
- [52. Localization](#52-localization)
- [53. Social Features and Privacy](#53-social-features-and-privacy)
- [54. Shared Trips and Collaboration](#54-shared-trips-and-collaboration)
- [55. Places, Activities and Travel Experiences](#55-places-activities-and-travel-experiences)
- [56. Offline Support and Synchronization](#56-offline-support-and-synchronization)
- [57. Progressive Web Application](#57-progressive-web-application)
- [58. Native Applications and Distribution](#58-native-applications-and-distribution)
- [59. Background Jobs](#59-background-jobs)
- [60. Logging and Observability](#60-logging-and-observability)
- [61. Backups and Recovery](#61-backups-and-recovery)
- [62. Database and Alembic Quality](#62-database-and-alembic-quality)
- [63. Self-hosting and Production](#63-self-hosting-and-production)
- [64. UI/UX Refinements](#64-uiux-refinements)
- [65. Accessibility and Responsive Validation](#65-accessibility-and-responsive-validation)
- [66. Testing](#66-testing)
- [67. Current Stable Test Checkpoint](#67-current-stable-test-checkpoint)
- [68. Technical Documentation and UML Diagrams](#68-technical-documentation-and-uml-diagrams)
- [69. Final Quality Phase](#69-final-quality-phase)
- [70. Product Decisions](#70-product-decisions)
- [71. Maintenance of This Document](#71-maintenance-of-this-document)

---

## 1. Product Foundation

### Application model
- [x] Self-hosted personal travel-history application
- [x] Multi-user accounts and private user-scoped records
- [x] Flutter Web client and native iOS/Android project targets
- [x] FastAPI backend, SQLite persistence and versioned REST API `/api/v1`
- [x] Explore, Trips, Map, Statistics and Profile navigation destinations
- [x] Historical travel recording as the primary product purpose
- [!] Native release/device validation (platform targets do not establish distribution readiness)
- [>] Future trip planning as a secondary capability

The backend owns persisted data and authorization. Trips organize independent records rather than owning them.

---

## 2. Backend Foundation

- [x] FastAPI, SQLAlchemy 2, Pydantic, pydantic-settings and Alembic
- [x] Repository, schema, domain and service boundaries
- [x] Dependency injection and authenticated request dependencies
- [x] Environment-based configuration
- [x] Explicit SQLite foreign-key enforcement and busy timeout
- [x] pytest and Ruff tooling
- [x] Domain validation shared by relevant write workflows
- [x] Reserved SQLite write transactions for sensitive concurrent mutations
- [x] Explicit read transactions for consistent personal exports
- [!] Dependency and production configuration audit
- [!] API contract and error consistency audit
- [?] Additional static type checking or dependency locking where justified

Routes may call repositories directly for simple reads; a service layer is not mandatory for every endpoint. See [backend architecture](../architecture/backend.md).

---

## 3. Frontend Foundation

- [x] Feature-first Flutter organization
- [x] Presentation, application, domain and data boundaries
- [x] Repository contracts and API implementations
- [x] DTO/domain mapping
- [x] flutter_bloc Cubit state management
- [x] Dio client and centralized authentication interceptor
- [x] Session-scoped dependencies
- [x] Native secure credential storage abstraction
- [x] SharedPreferences-based native server configuration
- [x] Generation and closed-state guards in relevant asynchronous workflows
- [x] Explicit loading, failure and empty states
- [!] Review duplicated presentation logic and dependency boundaries

See [frontend architecture](../architecture/frontend.md).

---

## 4. Design System

- [x] Dark and Light themes
- [x] Shared design tokens and responsive breakpoints
- [x] Adaptive native iOS and Material presentation
- [x] Shared authentication layout
- [x] Manrope bundled brand font and wordmark
- [x] Application logo, favicon and About branding
- [x] Native-only controls guarded from Web use
- [!] Final visual consistency across platforms
- [>] Further native icon and launch screen refinements
- [-] Web-compatible Cupertino presentation improvements as part of adaptive PWA work

---

## 5. Navigation and Cross-feature Synchronization

- [x] Authenticated application shell
- [x] Five main destinations and responsive navigation
- [x] Navigator-based secondary pages and contextual dialogs/sheets
- [x] Contextual entry to Trip and country details
- [x] Targeted refresh after relevant mutations
- [-] NAV-01 — Structured routing and persistent destination navigation
- [-] NAV-02 — Cross-feature invalidation with persistent destinations
- [-] NAV-03 — Reduce redundant loads without stale data
- [!] Browser back/forward, deep links, scroll and selection preservation validation
- [?] Adopt go_router as part of the dedicated navigation milestone, not as an existing dependency

The current shell switches the displayed destination; it is not an IndexedStack or a StatefulShellRoute. Persistent navigation must be designed together with freshness and session isolation.

---

## 6. Geographic Domain and Business Rules

- [x] Separate shared geographic catalogs and private personal records
- [x] Multiple country and city visits per destination
- [x] Independent Been, Lived and Wish states
- [x] Residence does not create a visit
- [x] Airport transit does not create a country visit
- [x] Standalone city visit does not automatically create a country visit
- [x] City residence contributes to country Lived state
- [x] Explicit wishlist records independent of visits
- [x] Trip associations explicit and optional
- [!] Review consistency of intentionally different Explore, Map and Statistics projections

See [domain model](../architecture/domain-model.md).

---

## 7. Country Catalog

- [x] Shared country catalog and stable country codes
- [x] Authenticated list and detail lookup
- [x] Country names and default continent metadata
- [x] Country-counting classifications
- [x] Bundled country map geometry
- [x] Catalog initialization separate from personal records
- [!] Review country/territory classifications and dataset attribution before release
- [>] Future catalog updates with compatibility validation

---

## 8. City Catalog

- [x] Shared city catalog and stable identifiers
- [x] Country relationship, population and coordinates
- [x] Authenticated search by query or country
- [x] Pagination and relevance ordering
- [x] Bulk city resolution (maximum 200 input IDs per request)
- [x] Native bundled read-only SQLite city catalog
- [x] Web API-backed city catalog
- [x] Lazy native catalog initialization
- [!] Validate local/API search equivalence, Unicode behavior and catalog-version compatibility
- [-] Automatic catalog synchronization (not an offline personal-data feature)

---

## 9. Geographic Search and Destination Selection

- [x] Country and city selection workflows
- [x] Country-scoped city discovery
- [x] Search and destination filtering
- [x] City reference resolution separate from personal visits
- [x] Map-specific destination search
- [!] Validate keyboard navigation, empty states and narrow layouts
- [?] Additional search ranking and multilingual aliases when justified

---

## 10. Partial Dates and Temporal Validation

- [x] DAY, MONTH and YEAR precision for visits and Trips
- [x] Canonical normalization without losing original precision
- [x] Earliest/latest bounds for uncertain dates
- [x] Inclusive range validation
- [x] Partial date update rules and precision-change validation
- [x] Optional Trip boundaries
- [x] Required residence boundaries with DAY or MONTH precision
- [x] No invented exact dates for uncertain historical information
- [!] Cross-platform date picker and formatting regression validation

---

## 11. Explore

- [x] Countries, Cities and Flights areas
- [x] Country catalog combined with personal visits, residences and wishlist
- [x] City aggregation from referenced personal destinations
- [x] Been, Lived, Wish and multiple-visit filtering
- [x] Independent status membership
- [x] Local filtering and sorting
- [x] Country and city detail navigation
- [x] Batched city resolution and stale-response protection
- [x] Previous complete city projection retained during source failures
- [!] Review refresh and navigation consistency

Explore country Wish requires an explicit country wishlist entry. Map uses a different projection for city wishlist entries.

---

## 12. Country Visits

- [x] Create, list, edit and delete personal country visits
- [x] Multiple visits to the same country
- [x] Partial date precision and notes
- [x] Ownership-scoped API access
- [x] Linked-city compatibility validation on update
- [x] Optional explicit Trip association during registration
- [x] Retry association without recreating the visit
- [x] Delete detaches linked city visits and removes Trip links without deleting the city visits
- [!] UX-CV-01 — Confirm dismissal of unsaved changes
- [!] UX-CV-02 — Explain deletion consequences accurately

---

## 13. City Visits

- [x] Create, list, edit and delete personal city visits
- [x] Multiple visits to the same city
- [x] Partial dates and notes
- [x] Standalone city visits
- [x] Optional parent country visit
- [x] Optional explicit Trip association
- [x] Ownership and destination validation
- [!] UX-CITY-01 — Traveler-friendly association labels
- [!] UX-CITY-02 — Display country names rather than ISO codes
- [?] UX-CITY-03 — Progressive disclosure for association options

---

## 14. Country and City Visit Associations

- [x] Explicit association with an existing country visit
- [x] Atomic creation of a new parent country visit with a city visit
- [x] Same-country validation
- [x] Partial-date containment checks
- [x] Minimal parent date expansion proposal
- [x] Explicit confirmation before expansion
- [x] Revalidate proposal under reserved write transaction
- [x] Reject stale confirmation
- [x] Atomic parent expansion and child mutation
- [x] Detach or replace parent during update
- [x] No automatic parent shrink after city deletion
- [!] Final manual validation of uncertain-date and concurrent confirmation scenarios

---

## 15. Residences

- [x] Create, list, edit and delete historical residence periods
- [x] Country-only or city-specific residence
- [x] Multiple periods for the same destination
- [x] Required start/end dates and DAY/MONTH precision
- [x] Possible and certain overlap classification
- [x] Explicit overlap confirmation rather than silent rejection or merge
- [x] Revalidate overlap snapshots during write
- [x] Stale confirmation handling
- [x] Note-only update without unnecessary overlap confirmation
- [x] Independent from visits and Trips
- [!] Validate overlap feedback and long historical lists

---

## 16. Wishlist

- [x] Country and city wishlist entries
- [x] Exactly one destination per entry
- [x] Unique destination per user
- [x] Optional note
- [x] Explicit optional parent-country entry when adding a city
- [x] Atomic idempotent creation and existing-entry preservation
- [x] Note editing and entry deletion
- [x] Coexistence with Been and Lived
- [x] No automatic removal after recording a visit
- [!] Review optional prompt to remove a visited destination from wishlist
- [>] Trip-specific planning remains a separate capability

---

## 17. Airport Catalog

- [x] Shared airport catalog with IATA, ICAO, identifier and location metadata
- [x] Optional country relationship and coordinates
- [x] Authenticated search and detail lookup
- [x] Country and scheduled-service filters
- [x] Pagination and exact-code ranking
- [x] SQLite FTS candidate optimization for eligible queries
- [x] Escaped SQL substring matching
- [x] Airport selection in flight forms
- [!] Catalog update, licensing and search performance validation

---

## 18. Airline Catalog

- [x] Shared airline catalog with name, codes and callsign
- [x] Authenticated browse, search and detail lookup
- [x] Pagination and relevance ordering
- [x] Airline picker and manual airline name option
- [x] Manual name does not create a shared catalog entry
- [!] Catalog licensing, normalization and update review

---

## 19. Flights

- [x] Independent personal flight records
- [x] Create, list, edit, detail and delete
- [x] FLOWN and PLANNED status
- [x] Distinct departure and arrival airports
- [x] Departure date and optional local times/arrival date
- [x] Optional catalog airline or manual airline name
- [x] Flight number, cabin and supported optional aviation metadata
- [x] Ownership and catalog reference validation
- [x] Pagination and status filtering
- [x] Explicit Trip associations
- [x] No inferred country visit from airport transit
- [x] Delete removes association links without deleting Trips
- [!] UX-FLIGHT-01 — Prevent accidental default departure date
- [!] UX-FLIGHT-02 — Surface missing arrival-date validation
- [!] Final native flight-form and picker validation

---

## 20. Flight Timing and Time Zones

- [x] Local flight times stored separately from airport time zones
- [x] Backend ZoneInfo-based resolution
- [x] Detect valid, ambiguous, nonexistent and unavailable local times
- [x] UTC offset returned for valid local times
- [x] Duration derived only when both times resolve and elapsed time is nonnegative
- [x] Missing timing remains unavailable rather than invented
- [x] Reuse timing resolution in aviation statistics
- [!] Review DST transitions and catalog timezone coverage
- [-] Automatic external schedule/time enrichment

---

## 21. Advanced Aviation and Flight Tracking

TRAVEL-001 remains deferred beyond manual flight recording.
- [-] Real-time flight status
- [-] Delay and cancellation information
- [-] External aircraft and historical flight enrichment
- [?] Evaluate aviation API coverage, cost, terms and reliability
- [?] Define provider identity, caching and update strategy before integration
- [-] Flight notifications and scheduled tracking until a reliable provider exists

---

## 22. Trips

- [x] Independent user-owned Trip identity
- [x] Create, list, edit, detail and delete
- [x] Name, optional description and optional partial dates
- [x] Derived Upcoming, Ongoing, Completed and Undated status
- [x] Uncertainty-aware status classification
- [x] Independent details and association loading
- [x] Overview counts derived from associated records
- [x] Preserve underlying records when deleting Trip
- [!] UX-TRIP-01 — Unsaved changes confirmation
- [!] Final visual and date-boundary validation

See [Trips](trips.md).

---

## 23. Trip Associations

- [x] Explicit many-to-many Country Visit, City Visit and Flight links
- [x] Add, list and remove associations
- [x] Validate ownership of both Trip and associated record
- [x] Idempotent duplicate association creation
- [x] Remove association without deleting travel record
- [x] Create Trip during supported registration workflows
- [x] Create Trip with selected visits
- [x] Retry remaining associations without creating a second Trip
- [x] Batch association deduplication and stop on first failure
- [x] Reconcile associations after partial batch failure
- [x] Distinguish mutation failure from reload failure
- [!] UX-TRIP-02 — Improve association refresh feedback
- [!] Review lost-response behavior; separate HTTP writes are not globally atomic

---

## 24. Trip Suggestions and Date Compatibility

- [x] Partial-date compatibility calculation
- [x] Match, possible and no-match classification
- [x] Exclude already-associated records in relevant pickers
- [x] Deterministic suggestion ordering
- [x] Explicit user selection before association
- [x] No automatic Trip date modification
- [?] Extend suggestions to additional workflows only after inspecting current behavior
- [!] Validate uncertain-date edge cases and suggestion clarity

---

## 25. Trip Timeline

- [-] M4.7 — Dedicated chronological individual Trip timeline
- [-] Derived ordering of associated travel records
- [?] Representation of overlapping and uncertain dates
- [?] Future activities and places in the timeline

The existing global Statistics timeline and Trip overview are implemented but are not an individual Trip timeline.

---

## 26. Trip Planning

- [x] Trips may have future dates
- [x] PLANNED flight status
- [>] Trip-specific planned destinations distinct from historical visits
- [?] Planned-to-visited confirmation workflow
- [?] Itinerary organization and planning UX
- [-] Automatic conversion of planned records into historical visits

Planning must not compromise the independent historical record model.

---

## 27. Interactive Map

- [x] MapLibre renderer
- [x] Bundled world-country GeoJSON and local country style
- [x] Country and city projections
- [x] Been, Lived and Wish layers
- [x] City wishlist contributes parent-country Map Wish projection
- [x] Independent geographic and aviation loading
- [x] Local layer visibility and selection
- [x] Country/city contextual panels
- [x] Read-only map projection from personal records
- [!] UX-STATE-04 — Make Map loading failures understandable
- [!] Platform rendering and privacy/network validation
- [-] Multiple map styles, heatmaps, time-based exploration and map sharing (remaining MAP-001 scope)

---

## 28. Map Search and Destination Interaction

- [x] Map-specific search service and Cubit
- [x] Debounced search and stale-response protection
- [x] Progressive category results
- [x] Partial versus complete search failure handling
- [x] Destination selection and contextual details
- [x] Related country data loading
- [!] Review selection-clearing and context priority edge cases
- [!] UX-A11Y-03 — Keyboard and focus behavior

---

## 29. Map Aviation Layers

- [x] FLOWN-only airport and route projections
- [x] Paginated flight retrieval and unique airport resolution
- [x] Group routes by unordered airport pair while retaining directional metadata
- [x] Great-circle route geometry and antimeridian handling
- [x] Exclude unavailable coordinates from drawable geometry
- [x] Airport and flight-route layer controls
- [x] Separate aviation failure state
- [!] Validate dense routes, missing coordinates and native/Web rendering performance

---

## 30. Geography Statistics

- [x] Authenticated statistics overview and geographic coverage
- [x] Coverage union of explicit country visits and residence countries
- [x] Distinct destination counting
- [x] Continent coverage using catalog classifications
- [x] Geographic rankings, milestones and personal details
- [x] Wishlist and residence summaries
- [x] Travel timeline with first recorded destination years
- [x] Uncertain milestone date handling
- [~] Country-count and continent preference integration across all consumers
- [!] UX-STATE-02 — Preserve previous Statistics content after refresh failure
- [!] Verify denominator semantics and preference consistency
- [>] Additional historical travel trends where meaningful

---

## 31. Aviation Statistics

- [x] FLOWN-only global aviation metrics
- [x] Flight counts and distance calculations
- [x] Missing coordinates excluded from distance, not flight count
- [x] Duration derived using canonical timezone resolution
- [x] Airport and airline rankings
- [x] Longest/shortest flight records
- [x] Annual flight activity
- [x] Explicit handling of incomplete timing and distance data
- [~] Application-wide distance-unit presentation integration
- [!] Review metric-specific filters, ranking identity and data coverage
- [>] Further aviation insights (remaining STATS-001 scope)

---

## 32. Trip Statistics

- [x] Count all Trips and dated Trips
- [x] Country coverage from direct country and associated city visits
- [x] Trips with flight associations, including planned flights
- [x] Duration records for DAY-precision boundaries with inclusive day counts
- [x] Trip association records and insights
- [x] Average associations across all Trips including empty Trips
- [x] Trip activity visualization
- [!] Review distinction between global Trip country coverage and individual Trip overview
- [!] No assumption of a consistent snapshot across separate statistics requests

---

## 33. Profile

- [x] Profile identity and account entry points
- [x] Preferences and session management
- [x] Personal export/import entry points
- [x] Administration visibility based on current identity
- [x] About, version and legal information
- [-] Avatar uploads and image management
- [-] Biography, profile location and public profile
- [!] Final constrained-layout and accessibility validation

---

## 34. User Preferences

- [x] User-scoped persisted preferences
- [x] Effective defaults: Dark, English, kilometers and UN_195
- [x] Theme selection
- [x] Language preference storage
- [x] Distance-unit selection and centralized DistanceFormatter
- [x] PATCH preserves omitted fields and rejects invalid values
- [x] GET effective defaults without creating a row
- [~] Apply distance preference throughout Statistics, Flights and future displays
- [-] Full localization (separate workstream)
- [?] Additional measurement settings when justified

Canonical distance calculations and API values remain in kilometers.

---

## 35. Geographic Preferences and Continent Assignments

- [x] Country-counting preference persistence
- [x] Personal continent override policy
- [x] Supported alternative continent assignments
- [x] Validate override against catalog and allowed options
- [x] Selecting default removes override
- [x] Account-scoped read/write/reset operations
- [x] Shared catalog remains unchanged
- [~] Global application of counting preferences and overrides across geographic consumers
- [!] Verify Explore, Map, Statistics, rankings and percentages independently

---

## 36. Authentication and Multi-user

- [x] Persistent real users with username, display name, email and password hash
- [x] Active and administrator flags
- [x] Argon2id password hashing
- [x] Persistent Web and mobile AuthSession records
- [x] Hashed opaque session/refresh credentials
- [x] Unified authenticated identity resolution
- [x] Authorization header precedence without cookie fallback on invalid Bearer
- [x] User-scoped personal data and administrator authorization
- [x] No-store handling for sensitive responses
- [!] M9.8c final security audit remains outstanding

---

## 37. Web Authentication

- [x] Persistent HttpOnly session cookie
- [x] SameSite=Lax and Secure outside development
- [x] Cookie path `/api/v1`
- [x] Browser session restoration
- [x] Same-origin production Web/API deployment
- [x] Origin/Referer CSRF validation for unsafe cookie-bearing requests
- [x] Explicit trusted origins and development CORS configuration
- [!] Browser password-manager and reload/session persistence validation
- [!] HTTPS/reverse-proxy deployment verification

---

## 38. Native Authentication

- [x] Short-lived signed access token
- [x] Rotating refresh credential tied to mobile session
- [x] Refresh credential stored securely by server origin on client
- [x] Access token kept in memory
- [x] Conditional refresh rotation and rejection of obsolete credentials
- [x] Session expiry and revocation checks
- [x] Native server selection and health/setup probing
- [!] Real-device secure storage, login and restoration validation
- [!] Lost refresh response and network interruption behavior

---

## 39. Authentication Recovery

- [x] Centralized AuthCubit and API interceptor
- [x] Single-flight restoration and refresh
- [x] One eligible mobile request replay after refresh
- [x] Reject replay of unsupported request bodies
- [x] Session-generation checks to discard obsolete responses
- [x] Web unauthorized response invalidates current session
- [x] Definitive invalidation distinct from temporary unavailability
- [x] Administrator forbidden response can trigger identity revalidation
- [!] Validate concurrent session replacement and storage failure edge cases

---

## 40. Session Management and Logout

- [x] SEC-005 — Active session management UI
- [x] Current session identification and session type
- [x] Created, last-used and expiry information
- [x] Revoke individual other session
- [x] Revoke all other sessions
- [x] Current-session logout
- [x] Clear local authentication state
- [x] Revocation scoped to authenticated user
- [x] Revalidate acting session during sensitive revocation
- [-] AUTH-001 — Sliding expiration, richer device identification and periodic cleanup
- [!] Remote logout failure does not guarantee server revocation; validate recovery guidance

---

## 41. Initial Setup

- [x] Detect installation without users
- [x] First administrator creation
- [x] Setup disabled once a user exists
- [x] Reserved transaction prevents concurrent first-admin creation
- [x] Frontend setup flow and server probing
- [x] Separate setup from public registration
- [!] Fresh-install smoke test on supported deployment platforms

---

## 42. Public Registration

- [x] Administrator-configurable registration policy
- [x] Disabled by default
- [x] Effective availability requires existing users and enabled setting
- [x] Public registration endpoint
- [x] Username, display name, email and password validation
- [x] Duplicate identity rejection
- [x] Regular active account without administrator privileges
- [x] Recheck policy during account creation
- [x] Registration UI and return to Login with username prefilled
- [x] No automatic session creation after registration
- [!] Abuse prevention and concurrent registration resource review (M9.8c)

---

## 43. Account Management

- [x] Read and edit own account identity
- [x] Username, display name and email update
- [x] Normalization and uniqueness validation
- [x] Synchronize current authenticated identity
- [x] Change password with current-password verification
- [x] Reject password reuse
- [x] Revalidate original hash and acting session during mutation
- [x] Preserve acting session and revoke other sessions after password change
- [!] Final account form and concurrent update validation

---

## 44. Password Recovery

- [x] Administrator-mediated password reset for supported target accounts
- [x] Revoke target sessions after reset
- [-] AUTH-002 — Self-service password recovery
- [-] Email verification and SMTP integration
- [?] Dedicated operator recovery mechanism and recovery-token workflow

Administrator password reset is not equivalent to a self-service recovery flow.

---

## 45. Account Deletion

- [x] Permanent self-service account deletion
- [x] Current-password verification
- [x] Revalidate active user, password hash and session under write reservation
- [x] Prevent deletion of final active administrator
- [x] Remove owned personal records and sessions
- [x] Preserve shared reference catalogs and unrelated accounts
- [x] Clear Web cookie after successful deletion
- [x] Frontend confirmation and authentication transition
- [!] Validate full cascade and concurrent deletion behavior in release environment

External exports and backups are not erased by deleting an account.

---

## 46. Authentication Security and Abuse Prevention

M9.8c is intentionally deferred until closer to production readiness. Critical vulnerabilities discovered earlier must be fixed immediately.
- [-] SEC-001 — Login rate limiting by trusted client identity and normalized login identifier
- [-] Registration abuse prevention and HTTP 429/retry behavior
- [-] SEC-002 — Trusted reverse-proxy client IP resolution
- [-] SEC-003 — Privacy-preserving authentication security audit logging
- [-] SEC-004 — MFA/TOTP and recovery codes
- [-] Review password hashing resource protection and registration transaction duration
- [!] Review authentication, CSRF, authorization and session concurrency
- [!] Review sensitive responses, logs, configuration and data isolation
- [!] Resolve critical/high findings before unrestricted Internet exposure
- [!] Run automated and manual security regression validation

Configuration fields alone do not prove rate limiting is enforced.

---

## 47. User Administration

- [x] Administrator-only user list and creation
- [x] User identity and active/admin state presentation
- [x] Activate/deactivate accounts
- [x] Revoke sessions on deactivation
- [x] Reactivation does not restore revoked sessions
- [x] Administrative privilege changes
- [x] Password reset and session revocation actions
- [x] Revalidate acting administrator inside reserved write transaction
- [x] Last-active-administrator protection
- [!] Review all target restrictions and concurrent administrator mutations
- [-] Advanced RBAC, audit history and granular permissions

---

## 48. Instance Administration and Diagnostics

- [x] Instance settings and public instance metadata
- [x] Registration policy and instance branding
- [x] Server/API version metadata
- [x] Administrator overview and database diagnostics
- [x] Database connectivity and main-file size
- [x] Alembic current/expected revision diagnostics
- [x] Aggregate instance counts
- [x] Public liveness endpoint
- [!] Verify migration diagnostics path in installed Docker runtime
- [-] Advanced resource monitoring, integrity dashboard and automated recovery

Liveness is not a full readiness check; main-file size is not total SQLite storage.

---

## 49. Personal Data Export

- [x] Authenticated personal JSON export
- [x] Versioned `beenaround.personal-export` format (schema version 1)
- [x] Consistent SQLite read transaction
- [x] Portable record UUIDs separate from internal database identifiers
- [x] Country/city visits, residences, wishlist, flights and Trips
- [x] Trip associations and parent visit relationships translated to portable references
- [x] Preferences and continent overrides
- [x] Required shared catalog references
- [x] Exclude credentials, sessions, administrator privileges and other users
- [x] Platform-specific file delivery abstraction
- [!] Validate real-device sharing/download behavior
- [-] Scheduled or encrypted personal exports

Personal export is not a full instance backup.

---

## 50. Personal Data Import

- [x] Native BeenAround JSON file selection
- [x] Strict UTF-8/JSON/schema validation, duplicate-key and nonfinite-number rejection
- [x] Resource limits: 20 MiB, 50,000 personal records, 100,000 associations, 100,000 catalog references, 500 residences
- [x] Read-only catalog reference resolution
- [x] Stable portable identity matching
- [x] Non-destructive merge and duplicate avoidance
- [x] Preview new, unchanged and conflicting records
- [x] Block unresolved references and conflicts
- [x] Optional preference import disabled by default
- [x] Deterministic preview fingerprint bound to user, document, options and destination state
- [x] Explicit confirmation and stale-preview detection
- [x] Rebuild plan under reserved write transaction
- [x] Atomic persistence or rollback
- [x] Invalidate preview after file/options changes
- [x] Require reanalysis after uncertain confirmation failure
- [x] Session-scoped results and targeted post-import refresh
- [-] Destructive replacement, selective imports and individual conflict resolution
- [!] Large-file, reverse-proxy limit and native file-picker validation

The preview fingerprint is not an authentication credential. Import is synchronous transactional processing, not a persistent background job.

---

## 51. External Data Import and Integrations

- [-] Third-party travel history import formats
- [?] Evaluate Been, Flighty, AirTrail or other legitimate export formats when available
- [?] Define mapping, identity, conflict and licensing rules per source
- [-] External personal-data synchronization

Do not create shared catalog records through personal import or silently infer visits from external flight records.

---

## 52. Localization

- [x] English application presentation
- [x] Persisted language preference foundation
- [-] Full Flutter internationalization
- [-] Portuguese (Portugal) translation
- [-] Localized geographic names, dates and numbers
- [-] Language switching across all screens
- [?] Backend translation scope and fallback strategy
- [!] Localization and text-expansion testing when introduced

---

## 53. Social Features and Privacy

- [x] Private-by-default personal history
- [x] Authenticated ownership isolation
- [x] Self-hosted privacy model and operator responsibility guidance
- [x] Legal and licensing information accessible in application
- [x] Personal data access, export, import and deletion
- [-] SOCIAL-001 — User discovery, friends/follows and invitations
- [-] Optional public profiles and shared achievements
- [-] Granular opt-in visibility and privacy settings for future social features
- [?] Instance-specific legal/privacy configuration

Privacy by default does not imply end-to-end encryption or prevent authorized infrastructure access.

---

## 54. Shared Trips and Collaboration

- [-] TRAVEL-002 — Shared Trips
- [-] Explicit invitations and collaboration permissions
- [-] Shared itinerary and record visibility
- [?] Ownership and membership model
- [?] Revocation, removal and deletion semantics
- [?] Conflict handling and audit requirements

Never expose a user's independent travel history merely because a Trip is shared.

---

## 55. Places, Activities and Travel Experiences

- [>] Hotels, restaurants, attractions and other places
- [>] Activities and travel experiences within Trips
- [?] Place catalog/provider and licensing strategy
- [?] Personal notes, media and itinerary relationships
- [?] Independent versus Trip-specific identity model

These are future product capabilities, not implemented travel-record types in the reference snapshot.

---

## 56. Offline Support and Synchronization

- [x] Native read-only city reference catalog
- [-] TRAVEL-003 — Offline personal travel-history viewing
- [-] Offline visit and flight creation
- [-] Persistent mutation queue and synchronization
- [?] Conflict resolution, encryption and session isolation for cached personal data

Local reference catalog access does not establish offline-first personal history support.

---

## 57. Progressive Web Application

- [-] Adaptive installable PWA experience
- [-] Standalone mode and platform-adaptive Web controls
- [!] Review manifest, installation icons and maskable icons
- [!] Validate HTTPS secure context and service-worker/update behavior
- [!] Prevent inappropriate caching of sensitive personal data
- [!] Validate standalone authentication, safe areas and keyboard behavior

Use Web-compatible Flutter components rather than native-only UIKit controls.

---

## 58. Native Applications and Distribution

- [x] Flutter iOS and Android project targets
- [x] Native server configuration and authentication architecture
- [x] Native catalog and file delivery abstractions
- [!] Real-device iOS deployment validation
- [!] Android device/build validation
- [>] App signing, release packaging and distribution strategy
- [>] Native launch-screen and icon refinements
- [?] App Store and Play Store publication subject to owner decision

---

## 59. Background Jobs

- [-] OPS-001 — Persistent background-job infrastructure
- [-] Scheduled maintenance and expired-session cleanup
- [-] External aviation synchronization and enrichment
- [?] Introduce asynchronous import/export processing only if measured requirements justify it

Current native personal import does not require a separate worker service.

---

## 60. Logging and Observability

- [x] Container/process operational logging boundary
- [!] Review sensitive credential and travel-data logging
- [-] Structured authentication security audit events
- [-] Advanced monitoring and alerting
- [?] Retention and metrics guidance appropriate for self-hosted instances

Do not claim an in-app logs viewer or monitoring service exists.

---

## 61. Backups and Recovery

- [x] Persistent SQLite and catalog storage
- [x] Documented manual backup/update considerations
- [x] Personal export/import as separate user portability functionality
- [!] Validate consistent SQLite backup and complete restore rehearsal
- [!] Verify recovery of environment configuration and required catalog snapshots
- [!] Verify rollback after migration/update
- [-] Automated scheduled backups, retention and backup history
- [-] Administrative instance-wide restore UI

External backups may retain deleted personal information; operators control their retention.

---

## 62. Database and Alembic Quality

- [x] SQLite with SQLAlchemy and Alembic
- [x] Foreign keys enabled on application connections
- [x] Managed FTS tables excluded from Alembic autogenerate
- [x] Stable portable identity migration
- [x] Reserved write and explicit read transaction helpers
- [x] Ownership and relationship constraints
- [!] Validate migration from older real database snapshot
- [!] Run schema comparison and foreign-key checks on release candidate
- [!] Review SQLite lock contention and backup behavior
- [?] OPS-003 — PostgreSQL only if real concurrency/scalability requirements justify it

WAL operation is not established as a production guarantee.

---

## 63. Self-hosting and Production

### Deployment
- [x] Docker Compose source-based deployment
- [x] One-shot migration/catalog initialization service
- [x] FastAPI API service and Nginx Flutter Web service
- [x] Persistent data mount and external aviation catalog snapshots
- [x] Same-origin `/api` reverse proxy and SPA routing
- [x] Startup health/dependency gates
- [x] Production secret and trusted-origin configuration validation
- [x] Non-root backend and restricted container privileges
- [x] Application/server versioning
- [x] Private AMD64 deployment reported operational in M10
- [!] Fresh installation and GitHub-based update rehearsal
- [!] Missing aviation snapshot behavior and provisioning documentation
- [!] Full rollback rehearsal and production HTTPS validation
- [!] M9.8c security approval before unrestricted public exposure

### Distribution (M11)
- [>] Backend and frontend GitHub Actions validation
- [>] Docker build validation
- [>] Dependency/security and data licensing review
- [>] Release tags, changelog and compatibility guidance
- [?] Public repository/release publication is an owner decision
- [-] Prebuilt registry images and automated personal-server deployment are not current requirements

M10 private deployment completion does not establish stable public release readiness.

---

## 64. UI/UX Refinements

- [!] UX-CV-01 / UX-CV-02 — Country visit dismissal and deletion messaging
- [!] UX-CITY-01 / UX-CITY-02 — City association language and country names
- [?] UX-CITY-03 — Progressive disclosure
- [!] UX-FLIGHT-01 / UX-FLIGHT-02 — Departure defaults and arrival-date feedback
- [!] UX-TRIP-01 / UX-TRIP-02 — Trip dismissal and refresh feedback
- [!] UX-STATE-01 — Empty-state actions
- [!] UX-STATE-02 — Statistics refresh failure
- [!] UX-STATE-03 — Consistent success feedback
- [!] UX-STATE-04 — Map loading failure feedback

These are historical M8.6 findings awaiting individual current-source revalidation, not newly reproduced defects.

---

## 65. Accessibility and Responsive Validation

- [x] Responsive application shell and shared layouts
- [x] Adaptive controls with Web fallback
- [!] UX-A11Y-01 — Flight airport-field semantics
- [!] UX-A11Y-02 — Targeted accessibility regression tests
- [!] UX-A11Y-03 — Map keyboard and focus behavior
- [!] UX-RESP-01 — Larger accessibility text scaling
- [!] UX-RESP-02 — Statistics tab truncation on narrow screens
- [!] Screen reader, keyboard, contrast and safe-area validation
- [!] Desktop/ultrawide and mobile Web validation

---

## 66. Testing

### Backend
- [x] pytest test infrastructure
- [x] Authentication, CSRF, account and administration tests
- [x] Geographic catalog, visits, residence and wishlist tests
- [x] Flight timing, catalog and flight API tests
- [x] Trip association and date validation tests
- [x] Statistics and ownership tests
- [x] Migration, transaction and concurrency tests
- [x] Import parser and portable identity tests

### Frontend
- [x] Flutter test infrastructure
- [x] Application and feature test directories
- [x] Cubit, repository, domain and widget regression coverage
- [!] Full regression and analyzer rerun on release candidate
- [!] Manual device/browser validation supplements automated tests

Backend commands (from backend directory):

```bash
ruff check .
ruff format --check .
pytest -q
```

Frontend commands (from frontend directory):

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Test presence is not a claim that the tests passed in this review.

---

## 67. Current Stable Test Checkpoint

The project context records a historical audit checkpoint of **1,911 backend tests passed** and **3,640 frontend tests passed**. These are historical counts, not current suite sizes.

- [x] Historical full-suite checkpoint recorded
- [x] M10 private deployment and subsequent branding validation reported in project context
- [!] Establish a fresh baseline against the current repository revision
- [!] Record exact commands, results, date and commit after execution

No test suites were executed while preparing this tracker.

---

## 68. Technical Documentation and UML Diagrams

- [x] Documentation structure and Draw.io authoring decision
- [x] Architecture, feature, deployment, development and ADR documents prepared (48 files reported staged in the documentation workflow)
- [x] Consolidated technical analysis and 70-diagram inventory
- [~] UML construction and export work
- [!] Verify actual diagram files, source anchors, visual quality and manifest before publication
- [!] DOC-01 — Reconcile ADR index
- [!] DOC-02 — Editorial cleanup
- [!] DOC-03 — Maintain implementation status accurately
- [!] Confirm documentation commit and update central index

The private PROJECT_CONTEXT and detailed internal backlog remain separate from public repository documentation.

---

## 69. Final Quality Phase

### M12 product validation
- [!] Real-world core travel recording and editing workflows
- [!] Multi-user isolation and authentication/session validation
- [!] Map and Statistics accuracy with real travel data
- [!] Import/export round trip and deletion validation
- [!] Responsive, accessibility and performance review
- [!] Fresh installation, migration, update and recovery smoke tests
- [!] Security audit and remediation (M9.8c)
- [!] Full backend/frontend regression and static analysis
- [!] Review dependencies, licenses, secrets and tracked files
- [!] Resolve release-blocking findings and document accepted risks
- [!] Confirm release scope and owner approval

No global completion percentage is assigned: post-MVP scope is open and release readiness requires separate evidence.

---

## 70. Product Decisions

1. Personal travel history is the primary purpose; planning is secondary.
2. Visits, residences and flights are independent personal records.
3. Trips organize records without owning them.
4. Associations require explicit user action; suggestions never associate automatically.
5. Airport transit does not mark a country visited.
6. Partial dates retain precision; unknown exact dates are not invented.
7. Shared catalogs remain separate from private user data.
8. Backend enforces ownership and administrator authorization.
9. Personal travel history remains private by default.
10. Web uses HttpOnly sessions; native uses short-lived access tokens and rotating refresh credentials.
11. Registration defaults to closed; first setup and public registration are separate.
12. Portable identities are not authorization credentials.
13. Import is preview-based, additive and transactional.
14. SQLite remains the default until real requirements justify a change.
15. Source-based Docker Compose distribution is the current strategy.
16. Draw.io is the authoritative editable diagram format.
17. Do not introduce workers, providers or abstractions before a concrete need.
18. Private deployment, repository publication and stable release are separate milestones.

---

## 71. Maintenance of This Document

This tracker is the master feature-status index, not a substitute for detailed feature documentation or the private development handoff.

1. Inspect current source and tests before changing a status.
2. Reconcile historical backlog entries with later implementations.
3. Preserve existing backlog IDs and link detailed feature documentation.
4. Record test checkpoints only after actual execution.
5. Distinguish implemented scope from release readiness.
6. Update the tracker in the same logical change as relevant implementation work.
7. Keep private operational information and personal data out of the public repository.

## Related documentation

- [-] [Project README](../../README.md)
- [-] [Documentation index](../README.md)
- [-] [Architecture overview](../architecture/overview.md)
- [-] [Architecture decisions](../decisions/README.md)
- [-] [Testing](../development/testing.md)
- [-] [Docker deployment](../deployment/docker.md)
- [-] [Backup and restore](../deployment/backup-restore.md)
