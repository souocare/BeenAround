# ADR-0008: Portable Personal Data and Stable Record Identities

- **Status:** Accepted
- **Decision date:** M9.10 (exact date unknown)
- **Recorded:** 2026-12-05 (retrospective record)
- **Supersedes:** None
- **Superseded by:** None

## Context

BeenAround is self-hosted. Users must be able to transfer their personal travel history between independent installations without transferring their authentication account or requiring access to either database.

M9.9 introduced a versioned personal JSON export. M9.10 introduced native import, which required a stable way to recognize previously imported records. Internal primary keys alone are insufficient: a destination installation must be able to allocate its own keys while preserving the identity of records from the source document.

Travel content is not a reliable general-purpose identity. Two visits to the same destination with identical dates can represent distinct records. Trips can share names, and flights can have incomplete metadata. Deduplicating such records by content would risk losing legitimate history.

## Decision

Separate internal persistence identities from portable personal record identities. Preserve portable identities across export and import, while keeping ownership and relational integrity under the control of the destination instance.

### Identity model

The six personal record types have an internal UUID primary key and a non-null UUID `portable_id`:

- CountryVisit
- CityVisit
- Residence
- Flight
- Trip
- WishlistEntry

Each table enforces uniqueness on `(user_id, portable_id)`. Portable identity is scoped to the record type and owner, not globally across the installation. Different users may import the same history without sharing records or acquiring access to each other's data.

`PortableIdentityMixin` defaults the portable ID to the original internal ID when available in the insert context, otherwise to a new UUID. Import explicitly preserves the source portable ID and allocates a fresh internal UUID for each new record.

Database relationships and ordinary record APIs continue to use internal identities. Portable IDs are not credentials, authorization claims or substitutes for ownership checks.

### Portable document contract

Use the explicit `beenaround.personal-export` JSON format, currently schema version `1`. Its version is independent of the application, REST API and database migration versions.

The document contains personal records, their creation and update timestamps, explicit relationships, effective preferences, continent overrides and the catalog references needed to interpret them. It excludes account identity, credentials, sessions, administrator privileges, instance settings and other users' records.

The exported personal record `id` represents its portable identity. Translate the optional city-to-country visit relationship and all three types of Trip association to portable endpoint IDs. Associations do not need independent portable IDs because their endpoint pairs identify them.

Export must reject inconsistent or missing required relationships rather than silently omit them. Import resolves relationships against the authenticated destination user's records and translates portable endpoints back to internal keys.

### Catalog identity

Personal record identity is distinct from geographic and aviation catalog identity. Export includes the required reference subset, not a complete catalog dump. Import resolves references against existing destination catalogs and does not create or overwrite catalog entries.

Country codes are checked against alpha-3 codes, GeoNames city IDs against country codes, and OurAirports IDs against airport identifiers. Airlines use a source key where available, otherwise an unambiguous normalized-name and aviation-code match. Missing or incompatible required references block import.

See [Geographic Catalog Strategy](0003-geographic-catalog-strategy.md) and [Personal Data Import](../features/personal-data-import.md) for the resolution contract.

### Existing records and repeated imports

Migration `c8f21e7b4a63` backfills each existing record's portable ID from its internal ID, verifies the backfill and enforces non-nullability and owner-scoped uniqueness. Existing internal keys and relationships remain unchanged. This also preserves identities represented in earlier version 1 exports.

Import compares records of the same type and portable identity after catalog resolution:

| Destination state | Result |
| --- | --- |
| Identity absent | New record, subject to domain constraints. |
| Identity present with equivalent business content | Unchanged. |
| Identity present with different business content | Blocking conflict. |

Different portable IDs are not generally deduplicated by travel content. Wishlist entries additionally enforce destination uniqueness, and residences remain subject to overlap rules. These domain constraints are independent of portable identity.

Repeated import of equivalent records and associations is a merge operation, not a synchronization protocol. Destination-only records and associations are retained. Historical timestamps are preserved for newly imported records; they do not establish ownership or determine which conflicting version wins.

## Alternatives

The following comparisons explain the trade-offs of the adopted design; they are not a record of a formal historical shortlist.

| Approach | Trade-off |
| --- | --- |
| Reuse source primary keys directly | Couples installations and introduces primary-key collision risks when different accounts import the same history. |
| Generate unrelated identities on every import | Simplifies insertion but loses recognition of previously imported records. |
| Deduplicate by business content | Can collapse distinct legitimate travel records and makes identity dependent on editable fields. |
| Transfer a database or account backup | Preserves more instance state than a personal transfer requires and crosses account and operational boundaries. |

## Consequences

Portable identity adds one UUID column and an owner-scoped uniqueness constraint to each personal record table. Export and import must maintain identity mappings and validate relationship closure. New personal record types will require an explicit portability decision rather than automatic inclusion in the format.

The design supports transfers between accounts and installations without exposing database ownership semantics in the portable contract. It does not guarantee compatibility with missing catalog entries, provide automatic conflict resolution or synchronize subsequent edits across instances.

Downgrading the portable identity migration removes the portable columns. Internal keys survive, but distinct imported portable identities do not. Downgrade followed by upgrade is therefore not a lossless portability operation.

Personal exports contain sensitive travel information in unencrypted JSON. They are not substitutes for instance backups or account recovery. Operators must preserve the database, including portable identities, when backing up an installation.

## Implementation and validation

The identity migration, versioned export and native import are implemented. Dedicated migration tests and account API tests cover identity preservation, owner-scoped uniqueness, restoration across accounts, equivalent reimports, conflicts and relationship translation. Cross-platform delivery verification and operational backup restoration remain separate validation tasks.

The transactional preview and confirmation protocol is a separate architectural decision.

## Related documentation

- [Independent Travel Records](0001-independent-travel-records.md)
- [Explicit Trip Associations](0002-explicit-trip-associations.md)
- [Database Architecture](../architecture/database.md)
- [Personal Data Export](../features/personal-data-export.md)
- [Personal Data Import](../features/personal-data-import.md)
- [Backup and Restore](../deployment/backup-restore.md)
