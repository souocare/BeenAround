# Contributing to BeenAround

BeenAround is a self-hosted, multi-user application for recording and exploring travel history. Preserving personal records accurately and privately takes priority over future trip planning.

Contributions should improve correctness, usability, accessibility, security, performance, testing or documentation. Prefer focused changes over speculative abstractions and unrelated refactoring.

## Before starting

Read the [Architecture Overview](../architecture/overview.md), [Development Conventions](conventions.md) and the relevant [feature documentation](../README.md#features). Inspect the current implementation and tests before proposing changes.

Discuss substantial changes before implementation, especially those affecting authentication, ownership, date precision, Trip associations, personal data portability, database migrations or shared catalogs. A change in one of these areas can affect stored history and multiple clients.

Follow [Getting Started](getting-started.md) to prepare a local environment. Use a disposable development database and synthetic records rather than a production instance. Dependency requirements are maintained in `backend/pyproject.toml` and `frontend/pubspec.yaml`.

## Reporting problems

Check whether the behavior is already documented or reported. A useful bug report includes:

- Actual and expected behavior.
- Reproduction steps using fabricated data where possible.
- Platform, application version and repository revision, when known.
- Relevant sanitized logs, screenshots or recordings.
- Whether the problem also occurs on a clean development database, if tested.

Travel history can reveal a person's home, routines and movements. Never attach production databases, real travel timelines, identifying coordinates, private exports, `.env` files, passwords, cookies or tokens to public reports.

Report potentially exploitable vulnerabilities privately to the maintainer through an available private channel. Do not publish exploit instructions or affected user data. A dedicated reporting address and formal disclosure process have not yet been established in this guide.

## Development workflow

1. Inspect the affected code, tests and documentation.
2. Identify the domain rules, API contracts, permissions and UI states involved.
3. Choose the smallest maintainable solution. Discuss significant trade-offs before implementing it.
4. Implement one coherent change without unrelated modifications.
5. Add or update tests for successful behavior and meaningful failures.
6. Run the relevant formatting, analysis and test commands.
7. Update affected documentation and architectural decisions.
8. Review the diff and report the checks actually performed.

For bug fixes, reproduce the problem and address its underlying cause. Add a regression test that fails without the fix whenever practical. Do not weaken existing assertions to accommodate an unintended behavior change.

For new features, consider the complete workflow, including empty states, errors, retries, confirmation, accessibility and privacy. Clearly distinguish exploratory prototypes from changes intended for production.

## Protect travel history

The following rules apply across backend and frontend changes:

- Visits, residences and flights exist independently of Trips. Deleting a Trip must not delete its associated travel records.
- Countries and cities support repeated visits. Trip associations are explicit; suggestions never create links automatically.
- Airport transit does not imply a country or city visit.
- Preserve supported date precision and do not invent missing dates. Respect the confirmation workflows for CountryVisit date expansion and residence overlaps.
- Been, Lived and Wish represent independent destination states.
- Private records and derived results are scoped to their authenticated owner. Authorize both endpoints of an association.
- Preserve portable identities and the non-destructive import contract. Do not treat personal exports as complete instance backups.

Consult the [Domain Model](../architecture/domain-model.md) and relevant feature guides for exact constraints. A deliberate change to an invariant requires a reviewed design decision, tests and compatibility or migration work where applicable.

## Backend and frontend changes

Follow the existing feature and layer boundaries. The [Backend Architecture](../architecture/backend.md) and [Frontend Architecture](../architecture/frontend.md) explain their responsibilities; [Development Conventions](conventions.md) describes the coding standards.

Keep reusable business rules centralized and enforce them on the backend. Client-side validation improves feedback but is not an authorization or integrity boundary. Use established authentication dependencies, user-scoped queries and transaction helpers. Do not trust a client-supplied owner ID.

Preserve the distinction between omitted fields and explicit `null` in partial updates. Review request schemas, response formats, status codes and error handling before changing an API contract. Update affected Flutter consumers and [API Design](../architecture/api-design.md) together.

On the frontend, reuse the existing repositories, Cubits, networking configuration and theme system. Keep API calls out of widget `build()` methods. Handle asynchronous failures and partial success without allowing obsolete responses to overwrite current state. Verify adaptive layouts, dark and light themes, and relevant platform behavior.

## Database and catalog changes

Schema changes require Alembic migrations. Review the existing revision history and assess how the change affects existing data, foreign keys, indexes and uniqueness constraints.

Preserve atomicity and rollback behavior. For read-before-write rules that depend on current database state, use the established SQLite write transaction strategy and test competing writers. See [Database Architecture](../architecture/database.md).

Test migrations against representative existing data, not only an empty schema. Do not claim a downgrade is safe without verifying its effects. Explain backup and recovery requirements when a transformation loses information or cannot be reversed safely.

For geographic and aviation catalog changes, record the source, version or retrieval date when available, license, attribution, normalization and rebuild procedure. Preserve stable identifiers and existing references. Assess the privacy, reliability and maintenance costs of new external dependencies. See [Geography Data](../GEOGRAPHY_DATA.md).

## Security and privacy

Review ownership on reads, writes, nested resources and aggregate queries. Authentication changes must preserve session validation, refresh and revocation behavior, browser CSRF protection and client origin restrictions.

Use synthetic fixtures and avoid logging credentials or identifying travel information. Security-sensitive changes need negative tests, including attempts to access another user's records. Review administrative operations for privilege escalation and account lifecycle constraints.

See [Security](../architecture/security.md) and [Authentication Architecture](../architecture/authentication.md).

## Quality checks

Run commands from the respective backend and frontend directories. Activate the backend development environment first.

Backend:

```bash
ruff format --check .
ruff check .
python -m pytest -q
```

Frontend:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Start with focused tests and run broader suites when shared rules or infrastructure change. Database changes need migration and integrity checks; concurrency-sensitive changes need race-condition tests. Native plugins, MapLibre rendering, file handling and platform networking may require device-level verification beyond widget tests.

Report failures, skipped checks and platform limitations accurately. A documentation-only correction generally needs link and formatting checks rather than a full runtime test run. See [Testing](testing.md) for the complete strategy.

## Branches and commits

Use a descriptive working branch for contributions where appropriate, based on the repository's current default branch. For example, `fix/country-visit-date-validation` or `docs/trip-associations`. This is a recommended workflow, not an enforced branch policy.

Keep commits small and logically independent. Prefer the existing commit style, with an optional scope:

```text
fix(account): protect ownership boundaries during account deletion
feat(catalogs): add normalized aviation catalog export utility
docs: clarify flight timezone validation
```

Before committing, review both staged and unstaged changes:

```bash
git status --short
git diff --check
git diff
git diff --cached --check
git diff --cached
```

Do not include unrelated edits, private databases, environment secrets, signing material, local exports or generated build artifacts. Review untracked files explicitly; ordinary diffs do not show their contents.

## Documentation

Maintain documentation alongside implementation. Use clear English and distinguish implemented behavior from planned work.

| Change | Documentation |
| --- | --- |
| Feature behavior | `docs/features/` |
| Domain rules and entities | `docs/architecture/domain-model.md` |
| API contracts | `docs/architecture/api-design.md` |
| Architecture and security | Relevant page in `docs/architecture/` |
| Development workflow | `docs/development/` |
| Hosting, configuration and recovery | `docs/deployment/` |
| Geographic data | `docs/GEOGRAPHY_DATA.md` |
| Significant architectural decisions | `docs/decisions/` |

Record significant decisions in ADRs, including alternatives and consequences. Preserve the history of superseded decisions. Keep documentation links and indexes current. Draw.io is the preferred editable diagram format, with SVG exports for Markdown where appropriate. Diagrams must reflect the system they describe.

## Submitting a change for review

A pull request should explain the problem, the solution and the evidence supporting it. Include affected modules, user-facing changes, API or database compatibility, privacy implications and known limitations. Sanitized screenshots or recordings are useful for UI changes.

A suggested description is:

```markdown
## Summary
What changed and why?

## Verification
Checks performed and their results.

## Compatibility and migration
API, database or deployment changes and required actions, if any.

## Limitations
Known issues, trade-offs and outstanding platform checks.
```

This is guidance for review, not a mandatory repository template. Reviews should examine domain correctness, authorization, compatibility, failure recovery, accessibility and test quality as well as code style.

A change is ready for review when its purpose is clear, the implementation and tests support the intended behavior, relevant checks are reported, documentation is aligned and the diff contains no accidental changes or private data. Formal CI requirements, branch protection and contribution policies should be documented when adopted.

## Related documentation

- [Documentation Index](../README.md)
- [Getting Started](getting-started.md)
- [Development Conventions](conventions.md)
- [Testing](testing.md)
- [Architecture Decisions](../decisions/README.md)
