"""Internal planning contracts for native personal imports."""

from dataclasses import dataclass
from enum import StrEnum
from typing import Generic, TypeVar
from uuid import UUID

from app.schemas.personal_export import (
    ExportCityVisit,
    ExportContinentOverride,
    ExportCountryVisit,
    ExportFlight,
    ExportPreferences,
    ExportRecord,
    ExportResidence,
    ExportTrip,
    ExportTripAssociations,
    ExportWishlistEntry,
)


class PersonalImportRecordKind(StrEnum):
    """Supported personal record collections."""

    COUNTRY_VISIT = "country_visit"
    CITY_VISIT = "city_visit"
    FLIGHT = "flight"
    TRIP = "trip"
    RESIDENCE = "residence"
    WISHLIST_ENTRY = "wishlist_entry"


class PersonalImportConflictCode(StrEnum):
    """Blocking conflicts detected during import planning."""

    RECORD_CONTENT_MISMATCH = "record_content_mismatch"
    WISHLIST_DESTINATION_MISMATCH = "wishlist_destination_mismatch"
    RESIDENCE_OVERLAP = "residence_overlap"


class PersonalImportWarningCode(StrEnum):
    """Non-blocking conditions requiring visibility in the preview."""

    SOURCE_RESIDENCE_OVERLAP = "source_residence_overlap"


@dataclass(frozen=True, slots=True)
class PersonalImportConflict:
    """A blocking conflict involving an imported personal record."""

    kind: PersonalImportRecordKind
    source_id: UUID
    code: PersonalImportConflictCode
    existing_id: UUID | None = None


@dataclass(frozen=True, slots=True)
class PersonalImportWarning:
    """A non-blocking condition involving imported records."""

    kind: PersonalImportRecordKind
    source_id: UUID
    code: PersonalImportWarningCode
    related_id: UUID | None = None


RecordType = TypeVar(
    "RecordType",
    bound=ExportRecord,
)


@dataclass(frozen=True, slots=True)
class PersonalRecordImportPlan(Generic[RecordType]):
    """Import decisions for one personal record collection."""

    new: tuple[RecordType, ...]
    unchanged: tuple[UUID, ...]
    conflicts: tuple[PersonalImportConflict, ...]

    @property
    def new_count(self) -> int:
        return len(self.new)

    @property
    def unchanged_count(self) -> int:
        return len(self.unchanged)

    @property
    def conflict_count(self) -> int:
        return len(self.conflicts)


@dataclass(frozen=True, slots=True)
class PersonalPreferencesImportPlan:
    """Optional changes to user preferences and continent overrides."""

    preferences: ExportPreferences | None
    continent_overrides: tuple[ExportContinentOverride, ...]

    @property
    def has_changes(self) -> bool:
        return self.preferences is not None or bool(self.continent_overrides)


@dataclass(frozen=True, slots=True)
class PersonalImportPlan:
    """Complete merge plan for a validated personal import document."""

    country_visits: PersonalRecordImportPlan[ExportCountryVisit]
    city_visits: PersonalRecordImportPlan[ExportCityVisit]
    flights: PersonalRecordImportPlan[ExportFlight]
    trips: PersonalRecordImportPlan[ExportTrip]
    residences: PersonalRecordImportPlan[ExportResidence]
    wishlist_entries: PersonalRecordImportPlan[ExportWishlistEntry]

    new_associations: ExportTripAssociations
    unchanged_association_count: int

    preferences: PersonalPreferencesImportPlan

    warnings: tuple[PersonalImportWarning, ...]

    @property
    def conflicts(self) -> tuple[PersonalImportConflict, ...]:
        """Return all blocking personal record conflicts."""

        return (
            self.country_visits.conflicts
            + self.city_visits.conflicts
            + self.flights.conflicts
            + self.trips.conflicts
            + self.residences.conflicts
            + self.wishlist_entries.conflicts
        )

    @property
    def can_import(self) -> bool:
        """Whether the plan can be persisted without conflicts."""

        return not self.conflicts

    @property
    def new_record_count(self) -> int:
        return (
            self.country_visits.new_count
            + self.city_visits.new_count
            + self.flights.new_count
            + self.trips.new_count
            + self.residences.new_count
            + self.wishlist_entries.new_count
        )

    @property
    def unchanged_record_count(self) -> int:
        return (
            self.country_visits.unchanged_count
            + self.city_visits.unchanged_count
            + self.flights.unchanged_count
            + self.trips.unchanged_count
            + self.residences.unchanged_count
            + self.wishlist_entries.unchanged_count
        )

    @property
    def new_association_count(self) -> int:
        return (
            len(self.new_associations.country_visits)
            + len(self.new_associations.city_visits)
            + len(self.new_associations.flights)
        )

    @property
    def has_changes(self) -> bool:
        return (
            self.new_record_count > 0
            or self.new_association_count > 0
            or self.preferences.has_changes
        )
