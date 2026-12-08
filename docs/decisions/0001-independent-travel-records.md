# ADR-0001: Independent Travel Records

- **Status:** Accepted
- **Decision date:** Unknown (retrospective record)
- **Recorded:** 2026-11-22
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround primarily records personal travel history. A user may remember a stay in a country, a city visit, a flight or a period of residence without remembering the wider itinerary or wanting to create a named Trip. They may also decide to organize those events into a journey later.

Making Trips mandatory parents would force users to organize their history before recording it. It would also couple the lifecycle of historical records to an organizational structure that users may change or delete.

A visit represents an individual occurrence, not a Boolean property of a destination. Multiple visits to the same place must remain distinguishable, regardless of Trip membership.

## Decision

Country visits, city visits, residences and flights are first-class, user-owned records with lifecycles independent of Trips.

Users can register and manage these records without creating or selecting a Trip. A Trip groups existing records rather than owning their existence. Removing an association or deleting a Trip preserves the underlying travel records. A supported record may belong to more than one Trip without being copied.

Creating a visit or flight from a Trip is a contextual entry workflow. Once saved, the record exists independently, even if a subsequent association fails. Date compatibility may suggest an association, but it never establishes one automatically. The association rules are defined in [ADR-0002](0002-explicit-trip-associations.md).

Flight registration, airport transit and catalog membership must not create country or city visits implicitly.

## Rationale

Historical facts should survive changes in organization. Renaming, reorganizing or deleting a Trip does not change whether a flight or visit took place. Independent records also reduce registration friction and allow users to organize their history retrospectively.

Explore, Map and Statistics can derive travel history from authoritative records without requiring complete Trip membership. Overall travel counts must not count the same event twice simply because it belongs to multiple Trips. Trip-specific metrics may, of course, depend on those associations.

Independence also preserves a clear ownership boundary. Associating records with a Trip must not grant access to another user's history. Shared Trips would require a separate authorization decision.

## Architectural alternatives

The original decision is recorded retrospectively. No formal historical alternatives review is established. The following contrasts explain the trade-offs of the accepted model.

| Approach | Advantage | Trade-off |
| --- | --- | --- |
| Records owned by exactly one Trip | Simpler Trip-centric persistence and navigation | Requires Trip creation and couples record lifecycles to organization |
| Copies of records inside Trips | Self-contained Trip contents | Duplicate events, inconsistent edits and potential double-counting |
| Visited-destination flags only | Minimal storage | Loses repeated visits, dates and individual events |
| Independent records with explicit associations (accepted) | Durable history and flexible organization | Requires separate association operations, ownership checks and queries |

## Consequences

The interface and API must distinguish deleting a record from removing its association. Trip details must retrieve separately stored records, and association mutations must authorize both endpoints.

Contextual creation can succeed before association fails. Recovery must preserve the saved record and avoid recreating it unnecessarily. Statistics must distinguish underlying events from organizational memberships.

The additional relationship tables and queries are an accepted cost of preserving independent history.

## Implementation boundaries

The current model supports the following relationships:

| Record | Independent of Trips | Trip associations supported |
| --- | --- | --- |
| `CountryVisit` | Yes | Yes |
| `CityVisit` | Yes | Yes |
| `Residence` | Yes | No |
| `Flight` | Yes | Yes |
| `WishlistEntry` | Yes | No |

Wishlist entries represent travel intent rather than historical events. Their inclusion here clarifies their independence, not an expansion of the original historical-record decision.

The three association models (`TripCountryVisit`, `TripCityVisit` and `TripFlight`) use composite keys and foreign keys with cascading deletion of links. Deleting a Trip removes its links, not the linked visits or flights. Deleting a visit or flight removes its corresponding Trip links.

A city visit's optional relationship to a country visit is separate from Trip membership. Deleting the country visit clears that relationship rather than deleting the city visit. Geographic and aviation catalogs remain shared reference data, not personal history.

For current persistence constraints and API behavior, see the [Domain model](../architecture/domain-model.md), [Database](../architecture/database.md) and [Trip associations](../features/trip-associations.md).

## Verification requirements

Changes to record creation, deletion and association workflows must preserve these invariants:

- Valid country visits, city visits and flights can be created without a Trip.
- Unlinking a record or deleting a Trip preserves the original record, including records associated with multiple Trips.
- Deleting a record removes its association links without deleting the Trips.
- Failed contextual association does not erase a successfully saved record.
- Association operations reject cross-user access.
- Overall historical counts are not inflated by multiple Trip memberships.
- Flight registration does not fabricate geographic visits.

These are regression requirements, not a report of test execution.

## Related decisions and documentation

- [ADR-0002: Explicit Trip Associations](0002-explicit-trip-associations.md)
- [ADR-0005: SQLite Persistence](0005-sqlite-persistence.md)
- [Trips](../features/trips.md)
- [Trip associations](../features/trip-associations.md)
- [Statistics](../features/statistics.md)
