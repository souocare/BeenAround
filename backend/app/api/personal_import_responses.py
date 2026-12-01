"""Map internal personal import results to public API responses."""

from app.schemas.personal_import_result import (
    PersonalImportCatalogIssueResponse,
    PersonalImportConflictResponse,
    PersonalImportPreviewResponse,
    PersonalImportRecordCounts,
    PersonalImportSummary,
    PersonalImportWarningResponse,
)
from app.services.personal_import import PersonalImportPreview
from app.services.personal_import_plan import (
    PersonalImportPlan,
    PersonalRecordImportPlan,
)


def _record_counts(
    plan: PersonalRecordImportPlan,
) -> PersonalImportRecordCounts:
    """Return public counts for one personal record collection."""

    return PersonalImportRecordCounts(
        new=plan.new_count,
        unchanged=plan.unchanged_count,
        conflicts=plan.conflict_count,
    )


def build_import_summary(
    plan: PersonalImportPlan,
) -> PersonalImportSummary:
    """Return the public summary of a complete import plan."""

    return PersonalImportSummary(
        country_visits=_record_counts(plan.country_visits),
        city_visits=_record_counts(plan.city_visits),
        flights=_record_counts(plan.flights),
        trips=_record_counts(plan.trips),
        residences=_record_counts(plan.residences),
        wishlist_entries=_record_counts(plan.wishlist_entries),
        new_records=plan.new_record_count,
        unchanged_records=plan.unchanged_record_count,
        conflicting_records=len(plan.conflicts),
        new_associations=plan.new_association_count,
        unchanged_associations=plan.unchanged_association_count,
        preferences_changed=(plan.preferences.preferences is not None),
        continent_overrides_changed=len(
            plan.preferences.continent_overrides,
        ),
    )


def build_import_preview_response(
    preview: PersonalImportPreview,
    *,
    include_preferences: bool,
) -> PersonalImportPreviewResponse:
    """Return a safe public representation of an import preview."""

    plan = preview.plan

    return PersonalImportPreviewResponse(
        can_import=preview.can_import,
        has_changes=preview.has_changes,
        include_preferences=include_preferences,
        summary=(build_import_summary(plan) if plan is not None else None),
        catalog_issues=[
            PersonalImportCatalogIssueResponse.model_validate(
                issue,
                from_attributes=True,
            )
            for issue in preview.resolution.issues
        ],
        conflicts=[
            PersonalImportConflictResponse.model_validate(
                conflict,
                from_attributes=True,
            )
            for conflict in (plan.conflicts if plan is not None else ())
        ],
        warnings=[
            PersonalImportWarningResponse.model_validate(
                warning,
                from_attributes=True,
            )
            for warning in (plan.warnings if plan is not None else ())
        ],
        preview_token=preview.preview_token,
    )
