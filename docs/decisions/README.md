# Architecture Decision Records (ADRs)

Architecture Decision Records explain why BeenAround adopts significant domain rules and technical approaches, including their costs and limitations. They complement the current-state [architecture](../architecture/) and [feature documentation](../features/), rather than replacing them.

## Decision index

| ADR | Status | Decision |
| --- | --- | --- |
| [0001 — Independent Travel Records](0001-independent-travel-records.md) | Accepted | Personal travel records exist independently of Trips. |
| [0002 — Explicit Trip Associations](0002-explicit-trip-associations.md) | Accepted | Trip membership requires explicit user intent. |
| [0003 — Geographic Catalog Strategy](0003-geographic-catalog-strategy.md) | Accepted | Shared local reference catalogs separate geographic identity from personal history and geometry. |
| [0004 — Authentication and Sessions](0004-authentication-and-sessions.md) | Accepted | Server-authoritative sessions with platform-specific credential handling. |
| [0005 — SQLite Persistence and Transaction Strategy](0005-sqlite-persistence.md) | Accepted | SQLite persistence with explicit migrations and coordinated transactions. |
| [0006 — MapLibre and Geographic Rendering Strategy](0006-mapping-technology.md) | Accepted | MapLibre rendering with bundled country geometry and independent travel projections. |
| [0007 — Geographic Counting and Continent Preferences](0007-geographic-counting-and-continent-preferences.md) | Accepted | Per-user geographic interpretation remains separate from geographic identity. |
| [0008 — Portable Personal Data and Stable Record Identities](0008-portable-personal-data-and-stable-record-identities.md) | Accepted | Stable portable identities are separate from local primary keys. |
| [0009 — Preview-Based Transactional Data Import](0009-preview-based-transactional-data-import.md) | Accepted | Explicit preview and confirmation precede an atomic, non-destructive merge. |
| [0010 — Source-Based Docker Distribution](0010-source-based-docker-distribution.md) | Accepted | Source-built application images and Docker Compose support self-hosted deployment. |

An accepted decision is not a declaration that every associated feature, integration or operational validation is complete. Consult the individual ADR and current-state documentation for implementation status and outstanding limitations.

## When to write an ADR

Record decisions that define core domain invariants, cross feature boundaries, change security or privacy guarantees, are costly to reverse, or introduce significant technical or operational trade-offs. Routine refactors, isolated UI changes and bug fixes normally belong in code, tests and feature documentation.

Keep one substantive decision per file under `docs/decisions/`. Allocate the next unused four-digit number in creation order and use a descriptive lowercase, hyphenated filename. Do not reuse or renumber existing records.

## Decision lifecycle

| Status | Meaning |
| --- | --- |
| `Proposed` | Under consideration; not yet authoritative. |
| `Accepted` | Adopted and applicable to the project. |
| `Superseded` | Replaced by a newer decision; link to the replacement. |
| `Deprecated` | No longer recommended, without necessarily having a direct replacement. |

Record the decision date in ISO format (`YYYY-MM-DD`) when known. For retrospective records, identify the known milestone or period, or explicitly mark the date as unknown. Record the documentation date separately.

Preserve the reasoning behind accepted decisions. Correct factual errors, outdated references and minor clarifications in place. If the decision itself changes materially, create a new ADR, mark the previous one `Superseded`, and link both records. Update this index and the affected current-state documentation when a decision is added or its status changes.

## ADR template

```markdown
# ADR-NNNN: Short Decision Title

- **Status:** Proposed
- **Decision date:** Unknown
- **Recorded:** YYYY-MM-DD
- **Supersedes:** None
- **Superseded by:** None

## Context

Describe the problem, relevant constraints and domain requirements.

## Decision

State the chosen approach and its boundaries.

## Rationale

Explain why the approach fits BeenAround's requirements.

## Alternatives considered

Describe documented alternatives and their trade-offs. If historical
alternatives are unknown, say so. Label retrospective comparisons separately.

## Consequences

Describe benefits, costs, limitations and operational implications.

## Enforcement and verification

Identify the relevant invariants, implementation boundaries and tests.
Distinguish verified behavior from pending validation.

## Related documentation

Link to related ADRs and current-state documentation using relative paths.
```

Adapt the sections to the decision without losing its context, rationale or consequences. Implementation evolution and outstanding limitations may warrant separate sections.

## Writing and verification

- Distinguish domain rules, implementation choices and future plans.
- Verify implementation claims against relevant code, migrations and tests. Do not infer successful test execution from the existence of tests.
- Preserve historical uncertainty rather than inventing dates, deliberations or performance results.
- Document trade-offs and limitations, not only benefits.
- Avoid duplicating detailed API contracts, schemas and UI workflows from current-state documentation.
- Keep secrets, credentials, personal travel records and private infrastructure identifiers out of ADRs.
- Use relative links to related documents and verify source paths before referencing them.

## Relationship to project documentation

The project context is the chronological development handoff. ADRs preserve significant architectural decisions, while architecture and feature documents describe the current implementation. If historical plans differ from the code, establish the actual behavior and document any material change of decision explicitly.

Editable architecture and UML diagrams are planned in Draw.io (`.drawio`), with SVG exports under [diagrams](../diagrams/). Diagram creation remains deferred until the documentation review is complete. An ADR does not require a diagram to be accepted.
