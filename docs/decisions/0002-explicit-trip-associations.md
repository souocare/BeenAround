# ADR-0002: Explicit Trip Associations

- **Status:** Accepted
- **Decision date:** Unknown (retrospective record)
- **Recorded:** 2026-11-22
- **Supersedes:** None
- **Superseded by:** None

## Context

[ADR-0001](0001-independent-travel-records.md) establishes independent travel records. Trips organize those records into journeys, but neither geographic proximity nor overlapping dates establishes that a record belongs to a particular journey. Trips may overlap, have incomplete dates or be created long after the events they describe. Historical visits may be known only to the month or year.

Users can register records in Explore, select existing records in Trip Details or create records from a Trip context. These workflows need consistent membership semantics without hidden changes to travel history.

## Decision

Trip membership requires explicit user intent. Suggestions, navigation and unrelated edits must never establish membership automatically.

Country visits, city visits and flights support optional many-to-many associations with Trips. Each association references an existing record without copying it or transferring ownership. Residences and global wishlist entries do not participate in these relationships.

Country and city memberships are independent. Linking a city visit does not link its parent country visit, and linking a country visit does not link its city visits. The optional CityVisit–CountryVisit relationship remains separate from Trip membership. Flight associations do not create geographic visits.

Trip dates and record dates remain independent. Adding or removing a membership does not expand Trip dates; editing dates does not rewrite records or invalidate existing links. Date compatibility is advisory, not a condition for manual association.

The backend must authorize both endpoints of every association mutation. Repeated additions of the same pair are idempotent. Unlinking removes only that relationship, whereas deleting a record removes its memberships. Deleting a Trip preserves the underlying records.

Record creation and subsequent association are separate persistence steps. If association fails after creation succeeds, preserve the saved record and retry against its existing identity. The same principle applies when a newly created Trip cannot be linked to all selected visits.

## Advisory date compatibility

Suggestions respect day, month and year precision rather than treating partial dates as exact dates. The shared compatibility calculation distinguishes three outcomes:

| Classification | Meaning |
| --- | --- |
| `match` | Overlap is guaranteed by the known date bounds |
| `possible` | Overlap is possible but not guaranteed |
| `none` | Overlap is impossible or the available boundaries are insufficient or invalid |

Suggestions work in both directions for country and city visits: visit registration can suggest Trips, and Trip creation can suggest existing visits. Selecting a suggestion changes pending selection; explicit submission persists the relationship. Manual selection remains available for undated Trips and records outside the suggested ranges. Flight membership uses explicit selection rather than this bidirectional date-suggestion workflow.

See [Trips](../features/trips.md) for the interval comparison and ranking rules.

## Rationale

Date overlap cannot establish user intent. Automatically grouping records would produce misleading histories when journeys overlap or historical dates are uncertain. Suggestions reduce the effort of organizing records without making that decision on the user's behalf.

Separate memberships also allow users to reorganize journeys without changing historical facts. A saved visit or flight remains valuable even when a subsequent association fails. Idempotent association creation makes recovery safer without requiring another record creation.

## Architectural alternatives

No formal contemporaneous alternatives review is established. These contrasts explain the trade-offs of the accepted approach rather than reconstructing a historical decision process.

| Approach | Advantage | Trade-off |
| --- | --- | --- |
| Automatic date-based linking | Less manual interaction | Uncertain dates and overlapping journeys can produce incorrect memberships |
| Automatic geographic linking | Convenient destination grouping | Geographic containment does not establish journey membership |
| Single Trip foreign key per record | Simpler relationship | Restricts records to one Trip |
| Copy records into Trips | Self-contained Trip contents | Duplicate history and inconsistent edits |
| Explicit many-to-many links with suggestions (accepted) | Preserves intent and flexible organization | Requires selection workflows, association storage and recovery logic |

## Consequences

The interface must distinguish adding a record to a Trip, removing its membership and deleting the record itself. Users can cancel a contextual picker without losing a record already saved through it.

Association storage requires uniqueness and referential integrity. The backend remains responsible for ownership checks, regardless of which frontend workflow initiates a request. Global statistics count independent records rather than memberships; Trip-specific metrics use explicit links.

Multi-step creation and batch association can partially succeed. Recovery must communicate that outcome and preserve completed writes. The accepted model does not require atomicity across separate API requests.

## Implementation boundaries

The three association models use composite primary keys, cascading foreign keys and reverse indexes. Additions use conflict-safe insertion, and mutations validate ownership of both endpoints within a SQLite write transaction. Missing or foreign-owned endpoints return 404. Removing a missing membership also returns 404; idempotency applies to addition, not removal.

Trip Details uses multi-selection pickers for existing visits and flights. Contextually created records are selected in the picker and linked only after confirmation. Canceling the picker preserves saved records. Batch additions are sequential requests and may partially succeed. Visit registration and Trip creation provide recovery against persisted identities when subsequent linking fails.

The decision developed through M4.5 (visit associations), M4.6 (contextual visit registration), M5 UX-08E (precision-aware suggestions), M6.6 (flight associations) and M6.7 (picker consolidation). The current picker workflow supersedes the earlier presentation of a separate flight-association confirmation without changing the consent requirement.

For current API contracts, transaction boundaries and frontend state, see [Trip associations](../features/trip-associations.md).

## Verification requirements

Changes affecting membership must preserve the following invariants:

- Viewing suggestions, opening pickers and editing unrelated fields do not create links.
- Date suggestions preserve precision and never prevent deliberate manual association.
- Repeated additions do not duplicate memberships, and records can belong to several Trips.
- Country, city and parent-visit relationships remain independent.
- Cross-user association requests are rejected.
- Unlinking and Trip deletion preserve independent records.
- Failed post-creation linking preserves saved identities; retry does not intentionally recreate them.
- Membership changes do not rewrite dates or fabricate geographic visits.
- Global statistics do not multiply records by Trip membership.

These are regression requirements, not a report of test execution.

## Related decisions and documentation

- [ADR-0001: Independent Travel Records](0001-independent-travel-records.md)
- [ADR-0005: SQLite Persistence](0005-sqlite-persistence.md)
- [Domain model](../architecture/domain-model.md)
- [Trips](../features/trips.md)
- [Trip associations](../features/trip-associations.md)
- [Statistics](../features/statistics.md)
