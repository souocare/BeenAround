"""Build non-destructive merge plans for personal data imports."""

from collections.abc import Sequence
from dataclasses import replace
from typing import TypeVar

from app.domain.residences import (
    ResidencePeriod,
    classify_residence_overlap,
)
from app.domain.visit_dates import DatePrecision
from app.schemas.personal_export import (
    ExportPersonalData,
    ExportRecord,
    ExportResidence,
    ExportTripAssociations,
    ExportWishlistEntry,
)
from app.services.personal_import_plan import (
    PersonalImportConflict,
    PersonalImportConflictCode,
    PersonalImportPlan,
    PersonalImportRecordKind,
    PersonalImportWarning,
    PersonalImportWarningCode,
    PersonalPreferencesImportPlan,
    PersonalRecordImportPlan,
)


RecordType = TypeVar(
    "RecordType",
    bound=ExportRecord,
)

_COMPARISON_EXCLUDED_FIELDS = {
    "id",
    "created_at",
    "updated_at",
}


def _records_are_equivalent(
    source: ExportRecord,
    existing: ExportRecord,
) -> bool:
    """Compare business content independently of record metadata."""

    return source.model_dump(
        exclude=_COMPARISON_EXCLUDED_FIELDS,
    ) == existing.model_dump(
        exclude=_COMPARISON_EXCLUDED_FIELDS,
    )


def _plan_records(
    source: Sequence[RecordType],
    existing: Sequence[RecordType],
    *,
    kind: PersonalImportRecordKind,
) -> PersonalRecordImportPlan[RecordType]:
    """Classify records using their stable portable identities."""

    existing_by_id = {record.id: record for record in existing}

    new: list[RecordType] = []
    unchanged = []
    conflicts: list[PersonalImportConflict] = []

    for record in source:
        current = existing_by_id.get(record.id)

        if current is None:
            new.append(record)
            continue

        if _records_are_equivalent(record, current):
            unchanged.append(record.id)
            continue

        conflicts.append(
            PersonalImportConflict(
                kind=kind,
                source_id=record.id,
                code=(PersonalImportConflictCode.RECORD_CONTENT_MISMATCH),
                existing_id=current.id,
            )
        )

    return PersonalRecordImportPlan(
        new=tuple(new),
        unchanged=tuple(unchanged),
        conflicts=tuple(conflicts),
    )


def _wishlist_destination(
    record: ExportWishlistEntry,
) -> tuple[str | None, int | None]:
    """Return the natural identity of a wishlist destination."""

    return (
        record.country_code,
        record.city_id,
    )


def _plan_wishlist(
    source: Sequence[ExportWishlistEntry],
    existing: Sequence[ExportWishlistEntry],
) -> PersonalRecordImportPlan[ExportWishlistEntry]:
    """Apply portable and natural wishlist identity rules."""

    plan = _plan_records(
        source,
        existing,
        kind=PersonalImportRecordKind.WISHLIST_ENTRY,
    )

    existing_by_destination = {_wishlist_destination(record): record for record in existing}

    new: list[ExportWishlistEntry] = []
    unchanged = list(plan.unchanged)
    conflicts = list(plan.conflicts)

    for record in plan.new:
        current = existing_by_destination.get(_wishlist_destination(record))

        if current is None:
            new.append(record)
            continue

        if _records_are_equivalent(record, current):
            unchanged.append(record.id)
            continue

        conflicts.append(
            PersonalImportConflict(
                kind=PersonalImportRecordKind.WISHLIST_ENTRY,
                source_id=record.id,
                code=(PersonalImportConflictCode.WISHLIST_DESTINATION_MISMATCH),
                existing_id=current.id,
            )
        )

    return PersonalRecordImportPlan(
        new=tuple(new),
        unchanged=tuple(unchanged),
        conflicts=tuple(conflicts),
    )


def _residence_period(
    record: ExportResidence,
) -> ResidencePeriod:
    """Build the domain period of a portable residence record."""

    return ResidencePeriod(
        started_on=record.started_on,
        started_on_precision=DatePrecision(
            record.started_on_precision,
        ),
        ended_on=record.ended_on,
        ended_on_precision=DatePrecision(
            record.ended_on_precision,
        ),
    )


def _plan_residences(
    source: Sequence[ExportResidence],
    existing: Sequence[ExportResidence],
) -> tuple[
    PersonalRecordImportPlan[ExportResidence],
    tuple[PersonalImportWarning, ...],
]:
    """Preserve source overlaps and block new independent overlaps."""

    plan = _plan_records(
        source,
        existing,
        kind=PersonalImportRecordKind.RESIDENCE,
    )

    unchanged_ids = set(plan.unchanged)

    # Equivalent residences included in the source document are
    # part of the restored history, not independent local records.
    independent_existing = [
        (record, _residence_period(record)) for record in existing if record.id not in unchanged_ids
    ]

    new: list[ExportResidence] = []
    conflicts = list(plan.conflicts)
    warnings: list[PersonalImportWarning] = []

    source_periods = [(record, _residence_period(record)) for record in source]

    for record in plan.new:
        period = _residence_period(record)

        overlapping = next(
            (
                current
                for current, current_period in independent_existing
                if classify_residence_overlap(
                    period,
                    current_period,
                )
                is not None
            ),
            None,
        )

        if overlapping is not None:
            conflicts.append(
                PersonalImportConflict(
                    kind=PersonalImportRecordKind.RESIDENCE,
                    source_id=record.id,
                    code=(PersonalImportConflictCode.RESIDENCE_OVERLAP),
                    existing_id=overlapping.id,
                )
            )
            continue

        new.append(record)

    # Report source overlaps only when at least one of the
    # Report at most one source overlap per new residence.
    for record in new:
        period = _residence_period(record)

        overlapping = next(
            (
                current
                for current, current_period in source_periods
                if (
                    current.id != record.id
                    and classify_residence_overlap(
                        period,
                        current_period,
                    )
                    is not None
                )
            ),
            None,
        )

        if overlapping is not None:
            warnings.append(
                PersonalImportWarning(
                    kind=PersonalImportRecordKind.RESIDENCE,
                    source_id=record.id,
                    code=(PersonalImportWarningCode.SOURCE_RESIDENCE_OVERLAP),
                    related_id=overlapping.id,
                )
            )

    return (
        replace(
            plan,
            new=tuple(new),
            conflicts=tuple(conflicts),
        ),
        tuple(warnings),
    )


def _plan_associations(
    source: ExportTripAssociations,
    existing: ExportTripAssociations,
) -> tuple[ExportTripAssociations, int]:
    """Add missing associations without removing local associations."""

    existing_country_visits = {
        (record.trip_id, record.country_visit_id) for record in existing.country_visits
    }

    existing_city_visits = {
        (record.trip_id, record.city_visit_id) for record in existing.city_visits
    }

    existing_flights = {(record.trip_id, record.flight_id) for record in existing.flights}

    new_country_visits = [
        record
        for record in source.country_visits
        if (
            record.trip_id,
            record.country_visit_id,
        )
        not in existing_country_visits
    ]

    new_city_visits = [
        record
        for record in source.city_visits
        if (
            record.trip_id,
            record.city_visit_id,
        )
        not in existing_city_visits
    ]

    new_flights = [
        record
        for record in source.flights
        if (
            record.trip_id,
            record.flight_id,
        )
        not in existing_flights
    ]

    unchanged_count = (
        len(source.country_visits)
        + len(source.city_visits)
        + len(source.flights)
        - len(new_country_visits)
        - len(new_city_visits)
        - len(new_flights)
    )

    return (
        ExportTripAssociations(
            country_visits=new_country_visits,
            city_visits=new_city_visits,
            flights=new_flights,
        ),
        unchanged_count,
    )


def _plan_preferences(
    source: ExportPersonalData,
    existing: ExportPersonalData,
    *,
    include_preferences: bool,
) -> PersonalPreferencesImportPlan:
    """Plan explicitly requested preference changes."""

    if not include_preferences:
        return PersonalPreferencesImportPlan(
            preferences=None,
            continent_overrides=(),
        )

    existing_overrides = {
        record.country_code: record.continent for record in existing.continent_overrides
    }

    overrides = tuple(
        record
        for record in source.continent_overrides
        if existing_overrides.get(record.country_code) != record.continent
    )

    preferences = source.preferences if source.preferences != existing.preferences else None

    return PersonalPreferencesImportPlan(
        preferences=preferences,
        continent_overrides=overrides,
    )


def build_personal_import_plan(
    source: ExportPersonalData,
    existing: ExportPersonalData,
    *,
    include_preferences: bool = False,
) -> PersonalImportPlan:
    """Build a merge plan without accessing or modifying the database.

    Source catalog identities must already have been resolved and
    remapped to destination identities.

    Both datasets must use portable personal identities.
    """

    residences, warnings = _plan_residences(
        source.residences,
        existing.residences,
    )

    associations, unchanged_association_count = _plan_associations(
        source.trip_associations,
        existing.trip_associations,
    )

    return PersonalImportPlan(
        country_visits=_plan_records(
            source.country_visits,
            existing.country_visits,
            kind=PersonalImportRecordKind.COUNTRY_VISIT,
        ),
        city_visits=_plan_records(
            source.city_visits,
            existing.city_visits,
            kind=PersonalImportRecordKind.CITY_VISIT,
        ),
        flights=_plan_records(
            source.flights,
            existing.flights,
            kind=PersonalImportRecordKind.FLIGHT,
        ),
        trips=_plan_records(
            source.trips,
            existing.trips,
            kind=PersonalImportRecordKind.TRIP,
        ),
        residences=residences,
        wishlist_entries=_plan_wishlist(
            source.wishlist_entries,
            existing.wishlist_entries,
        ),
        new_associations=associations,
        unchanged_association_count=unchanged_association_count,
        preferences=_plan_preferences(
            source,
            existing,
            include_preferences=include_preferences,
        ),
        warnings=warnings,
    )
