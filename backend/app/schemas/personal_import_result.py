"""Public response contracts for native personal data imports."""

from uuid import UUID

from pydantic import BaseModel, ConfigDict

from app.services.personal_import_plan import (
    PersonalImportConflictCode,
    PersonalImportRecordKind,
    PersonalImportWarningCode,
)
from app.services.personal_import_references import (
    CatalogReferenceKind,
    CatalogResolutionIssueCode,
)


class ImportResultModel(BaseModel):
    """Base model for personal import responses."""

    model_config = ConfigDict(
        extra="forbid",
        frozen=True,
    )


class PersonalImportRecordCounts(ImportResultModel):
    """Import decisions for one record collection."""

    new: int
    unchanged: int
    conflicts: int


class PersonalImportSummary(ImportResultModel):
    """Import decisions grouped by personal record collection."""

    country_visits: PersonalImportRecordCounts
    city_visits: PersonalImportRecordCounts
    flights: PersonalImportRecordCounts
    trips: PersonalImportRecordCounts
    residences: PersonalImportRecordCounts
    wishlist_entries: PersonalImportRecordCounts

    new_records: int
    unchanged_records: int
    conflicting_records: int

    new_associations: int
    unchanged_associations: int

    preferences_changed: bool
    continent_overrides_changed: int


class PersonalImportCatalogIssueResponse(ImportResultModel):
    """A catalog reference that could not be resolved."""

    kind: CatalogReferenceKind
    source_id: str | int
    code: CatalogResolutionIssueCode


class PersonalImportConflictResponse(ImportResultModel):
    """A blocking personal record conflict."""

    kind: PersonalImportRecordKind
    source_id: UUID
    code: PersonalImportConflictCode
    existing_id: UUID | None


class PersonalImportWarningResponse(ImportResultModel):
    """A non-blocking personal import warning."""

    kind: PersonalImportRecordKind
    source_id: UUID
    code: PersonalImportWarningCode
    related_id: UUID | None


class PersonalImportPreviewResponse(ImportResultModel):
    """Result of a read-only import preview."""

    can_import: bool
    has_changes: bool
    include_preferences: bool

    summary: PersonalImportSummary | None

    catalog_issues: list[PersonalImportCatalogIssueResponse]
    conflicts: list[PersonalImportConflictResponse]
    warnings: list[PersonalImportWarningResponse]

    preview_token: str | None


class PersonalImportResponse(ImportResultModel):
    """Result of a successfully committed personal import."""

    summary: PersonalImportSummary
