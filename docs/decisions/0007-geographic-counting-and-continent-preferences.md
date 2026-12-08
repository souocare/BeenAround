# ADR-0007: Geographic Counting and Continent Preferences

- **Status:** Accepted
- **Decision date:** November 2026 (M9.5; exact date unknown)
- **Recorded:** 2026-12-05 (retrospective record)
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround uses shared geographic catalogs to identify destinations. These catalogs include countries and territories, and assign each country a default continent. Neither catalog membership nor a single continent classification necessarily reflects every user's preferred convention for measuring travel history.

M8 introduced geographic statistics based on the existing catalog and personal records. M9.5 introduced account-level geographic preferences without changing those calculations. The distinction matters: changing a counting convention must not rewrite a user's travel history or change another user's results.

## Decision

Store geographic interpretation preferences separately from geographic identity and personal travel records. Keep the backend authoritative for supported conventions and configurable continent assignments.

Implement preference persistence, authenticated management and selection UI first. Defer applying those preferences to geographic calculations and visualization until the counting rules and catalog requirements have been defined and verified.

### Country counting conventions

Store the selected convention in `user_preferences.country_counting_system` as a constrained enum.

| Value | Intended convention |
| --- | --- |
| `un195` | 193 UN member states and two observer states; default preference. |
| `un197` | UN195 plus Kosovo and Taiwan. |
| `all_territories` | All supported countries and territories in the catalog. |

These values represent intended counting conventions, not implemented membership algorithms. The default preference does not imply that existing statistics already use a denominator of 195.

The M9.5 catalog baseline contains 249 entries and excludes Kosovo (`XK`). The availability of `un197` as a preference does not establish catalog support for all its intended members.

### Continent assignments

Keep the shared `Country.continent` value as the catalog default. Store only user-specific deviations in `user_continent_overrides`, identified by `(user_id, country_code)`.

The backend policy in `app/services/continent_assignment_policy.py` defines the configurable countries and their permitted classifications. The API supplies the options and effective values; clients must not maintain an independent policy.

| Countries | Permitted continents |
| --- | --- |
| Armenia, Azerbaijan, Cyprus, Georgia, Kazakhstan, Russia, Türkiye | Asia, Europe |
| Egypt | Africa, Asia |

Selecting the catalog default removes the override. Resetting an assignment restores that default. Overrides are private to the authenticated account and do not modify the shared catalog. Each effective assignment is a single continent; a multi-continent classification requires a separate domain decision.

### Domain boundaries

Changing either preference must preserve country and city identities, visits, residences, flights, wishlist entries and Trip associations. Airport transit does not establish a country visit. Geographic interpretation must remain separate from the rules that establish whether a destination was visited, lived in or explored.

Preferences are account data and can be included in personal data portability workflows under their existing import and export contracts.

## Rationale and alternatives

Separating interpretation from identity allows users to adopt different conventions without duplicating catalogs or losing historical records. Centralizing the policy on the server prevents platform-specific classification rules from diverging. Introducing persistence before aggregation avoids presenting incomplete counting semantics as established behavior.

The following comparisons are retrospective explanations of the trade-offs, not a record of a formal alternatives review.

| Approach | Trade-off |
| --- | --- |
| One fixed global convention | Simple and consistent, but does not support individual preferences. |
| Modify catalog classifications per user | Mixes shared reference data with personal interpretation and risks inconsistent identity or duplicated data. |
| Calculate classifications independently in each client | Allows local presentation changes but risks divergent results across platforms and backend statistics. |
| Account preferences with server-authoritative policy (chosen) | Preserves shared identities and user isolation, but requires coordinated integration into geographic consumers. |

## Implementation and consequences

M9.5 implements the preference enum, per-user overrides, authenticated API contracts and Flutter selection UI. Explore, Map and Statistics retain their existing geographic rules. In particular, geographic coverage uses the supported catalog denominator and continent aggregations use catalog classifications, not the saved overrides.

Before enabling preference-aware calculations:

- Define exact membership for each counting convention and resolve the missing Kosovo catalog entry.
- Decide how dependent territories and their parent countries contribute to totals without altering recorded visits.
- Define how effective continent assignments affect aggregation and coverage denominators.
- Apply consistent rules to relevant backend metrics and frontend visualizations while preserving intentional differences between visited and explored metrics.
- Ensure the UI distinguishes saved preferences from preferences actually applied to results.

No preference-aware counting algorithm or territory roll-up rule is accepted by this ADR. Those decisions remain open.

## Verification

Preference tests should cover defaults, valid and invalid assignments, user isolation, resetting to catalog defaults and preservation of personal records. Future integration tests must cover membership, deduplication, denominators, continent overrides and consistent results across affected consumers.

The M9.5 development record reports passing relevant Flutter tests. Final backend regression, migration, accessibility and cross-platform verification were still outstanding in that record; this ADR does not establish their completion.

## Related documentation

- [ADR-0001 — Independent Travel Records](0001-independent-travel-records.md)
- [ADR-0003 — Geographic Catalog Strategy](0003-geographic-catalog-strategy.md)
- [Preferences](../features/preferences.md)
- [Statistics](../features/statistics.md)
- [Explore](../features/explore.md)
- [Map](../features/map.md)
- [Personal Data Import](../features/personal-data-import.md)
- [ADR Index](README.md)
