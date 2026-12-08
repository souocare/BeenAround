# ADR-0009: Preview-Based Transactional Data Import

- **Status:** Accepted
- **Decision date:** M9.10 (exact date unknown)
- **Recorded:** 2026-12-05 (retrospective record)
- **Supersedes:** None
- **Superseded by:** None

## Context

Personal data portability requires more than the ability to insert records from an export. The destination account may already contain travel history, independently created records and relationships. Catalog identities may differ between installations, and the destination history may change between analysis and confirmation.

M9.10 established a native import workflow that preserves existing history, exposes conflicts before writing and requires explicit confirmation. Stable portable identities are a prerequisite for this workflow, as described in [ADR-0008](0008-portable-personal-data-and-stable-record-identities.md).

## Decision

Import native BeenAround documents through a two-stage preview and confirmation protocol. Use a deterministic, non-destructive merge policy and execute the confirmed plan in a single database transaction.

### Validation and merge policy

Treat the document as untrusted input. Validate its format, schema, resource limits, business rules and relationship closure before opening a database transaction. Resolve required geographic and aviation references against the destination catalogs without modifying them.

Classify personal records as new, unchanged or conflicting using owner-scoped portable identities and equivalent business content after catalog remapping. Preserve existing records and associations. Do not silently overwrite conflicting records or deduplicate independent records solely because their travel content matches.

Wishlist destination uniqueness and residence overlap rules require additional checks. Independent existing residence overlaps block import; overlaps within the source history may be preserved with warnings. Missing required catalog references and blocking record conflicts prevent the entire merge.

Preference import is optional and disabled by default. When enabled, replace differing effective general preferences and upsert supplied continent overrides, retaining destination overrides absent from the source. This is an explicit exception to the prohibition on overwriting existing travel records.

### Preview protocol

Expose authenticated endpoints for analysis and execution:

| Endpoint | Responsibility |
| --- | --- |
| `POST /api/v1/account/import/preview` | Analyze the original document without modifying personal data. |
| `POST /api/v1/account/import` | Confirm and execute the merge. |

Both endpoints accept the original JSON document and the `include_preferences` option. Preview uses an explicit SQLite read transaction to resolve references and read a consistent destination snapshot without reserving the writer lock.

Return the proposed changes, unchanged records, blocking issues and warnings. For an eligible plan, return a deterministic SHA-256 fingerprint binding the strategy version, authenticated user, original document digest, selected option, relevant existing personal data and resolved catalog identity mappings.

The fingerprint includes existing personal record timestamps and associations. Preferences and overrides are excluded when preference import is disabled. It does not hash every catalog field.

The token is not a credential, signed authorization grant or stored server-side plan. It has no explicit time-based expiration. Authentication and authorization remain independent requirements.

### Confirmation and transaction boundary

Confirmation requires the same document bytes, preference option and `X-Import-Preview-Token` header. Parse and validate the document again before opening a dedicated write transaction using `BEGIN IMMEDIATE`.

Rebuild the plan inside that transaction, after reserving the writer lock. Reject blocking issues with `import_blocked`; otherwise compare the recomputed fingerprint with the supplied token and reject mismatches with `stale_preview`. Both outcomes use HTTP 409 and require a new analysis before confirmation in the client workflow.

Persist only the rebuilt, approved plan. Allocate new internal identities, preserve source portable identities and historical timestamps, translate relationships using destination ownership-scoped mappings and apply optional preference changes. Commit once, after all changes have been applied. Roll back on persistence or commit failure.

A conflict-free plan with no changes is valid, but the client does not offer confirmation for it. Equivalent reimports after fresh analysis should not duplicate restored records or associations. This does not guarantee replayability of a token issued before a successful import.

### Client and security boundaries

Require explicit user confirmation after presenting the preview. Changing the selected document or preference option invalidates the previous analysis. Preserve the original bytes rather than reserializing the JSON.

The API derives destination ownership from authentication, never from document identifiers. Web requests remain subject to CSRF protection. Handled import responses use no-store caching policies. Bound request bodies to 20 MiB and enforce document collection limits before planning.

The client scopes asynchronous results to the originating session and invalidates the workflow when that session is lost. A lost response does not establish that the transaction failed; reanalysis is the appropriate way to reconcile an uncertain outcome.

## Alternatives

These comparisons explain the adopted design rather than establish a formal historical shortlist.

| Approach | Trade-off |
| --- | --- |
| Immediate import without preview | Fewer interactions, but users cannot review conflicts or proposed changes before writing. |
| Destructive replacement | Simpler restoration semantics, but risks losing independent destination history. |
| Partial import with skipped conflicts | Allows incremental progress but can leave incomplete relationships and less predictable restoration results. |
| Persist a server-side preview plan | Requires plan storage, lifecycle management and revalidation against concurrent changes. |
| Hold a write transaction during user review | Prevents intervening writes but creates unacceptable lock duration and couples database resources to user interaction. |

## Consequences

The preview and execution stages repeat validation and planning. This costs additional processing but avoids retaining server-side plans or holding database locks while users review results.

The fingerprint is deliberately conservative. Unrelated edits to relevant destination history or changes to catalog resolution may require another preview. A byte-level change to the source document, including whitespace, also invalidates the token.

Atomicity prevents partial restoration on persistence failure. It does not provide synchronization between installations, automatic conflict resolution or a guarantee that every valid export can be imported into every destination.

Large documents and existing histories can increase memory use, planning cost and write-lock duration. Resource limits constrain the input but do not establish a measured performance envelope.

The import service receives an authenticated user ID from the API boundary; it does not explicitly revalidate session revocation or account status inside the write transaction. Client session guards cannot undo a server-side commit. This remains a security review concern for long-running requests.

## Implementation and validation

The native import workflow is implemented. M9.10 validation recorded targeted backend and frontend coverage for parsing, catalog resolution, conflicts, cross-account restoration, repeated imports, stale previews, rollback, authentication and CSRF. Manual iOS validation was also recorded.

Manual Android and Web validation, large-document performance, concurrent resource consumption and authentication changes during long-running requests remain relevant release validation tasks.

Selective import, individual conflict resolution, destructive replacement, third-party formats and manual catalog mapping remain outside the initial implementation.

## Related documentation

- [Portable Personal Data and Stable Record Identities](0008-portable-personal-data-and-stable-record-identities.md)
- [SQLite Persistence](0005-sqlite-persistence.md)
- [Personal Data Import](../features/personal-data-import.md)
- [Personal Data Export](../features/personal-data-export.md)
- [Security](../architecture/security.md)
