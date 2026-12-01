"""Resolve imported catalog references against the destination instance."""

from dataclasses import dataclass
from enum import StrEnum

from app.models.airline import Airline
from app.repositories.personal_import import PersonalImportRepository
from app.schemas.personal_export import PersonalExport


class CatalogReferenceKind(StrEnum):
    """Supported shared catalog reference types."""

    COUNTRY = "country"
    CITY = "city"
    AIRPORT = "airport"
    AIRLINE = "airline"


class CatalogResolutionIssueCode(StrEnum):
    """Reasons why a catalog reference could not be resolved."""

    NOT_FOUND = "not_found"
    IDENTITY_MISMATCH = "identity_mismatch"
    AMBIGUOUS = "ambiguous"
    INSUFFICIENT_IDENTITY = "insufficient_identity"


@dataclass(frozen=True, slots=True)
class CatalogResolutionIssue:
    """An unresolved or incompatible source catalog reference."""

    kind: CatalogReferenceKind
    source_id: str | int
    code: CatalogResolutionIssueCode


@dataclass(frozen=True, slots=True)
class ResolvedCatalogReferences:
    """Mappings from source catalog identities to destination identities."""

    countries: dict[str, str]
    cities: dict[int, int]
    airports: dict[int, int]
    airlines: dict[int, int]


@dataclass(frozen=True, slots=True)
class CatalogResolutionResult:
    """Resolved references and any blocking catalog issues."""

    references: ResolvedCatalogReferences
    issues: tuple[CatalogResolutionIssue, ...]

    @property
    def is_resolved(self) -> bool:
        """Whether every required reference was resolved successfully."""

        return not self.issues


@dataclass(slots=True)
class _RequiredReferences:
    """Catalog identities required by the imported personal records."""

    countries: set[str]
    cities: set[int]
    airports: set[int]
    airlines: set[int]


def _collect_required_references(
    document: PersonalExport,
    *,
    include_preferences: bool,
) -> _RequiredReferences:
    """Collect directly and indirectly referenced catalog identities."""

    data = document.data

    countries = {visit.country_code for visit in data.country_visits}

    cities = {visit.city_id for visit in data.city_visits}

    airports: set[int] = set()
    airlines: set[int] = set()

    for flight in data.flights:
        airports.add(flight.departure_airport_id)
        airports.add(flight.arrival_airport_id)

        if flight.airline_id is not None:
            airlines.add(flight.airline_id)

    for residence in data.residences:
        countries.add(residence.country_code)

        if residence.city_id is not None:
            cities.add(residence.city_id)

    for entry in data.wishlist_entries:
        if entry.country_code is not None:
            countries.add(entry.country_code)

        if entry.city_id is not None:
            cities.add(entry.city_id)

    if include_preferences:
        countries.update(override.country_code for override in data.continent_overrides)

    countries.update(
        city.country_code for city in document.reference_data.cities if city.id in cities
    )

    countries.update(
        airport.country_code
        for airport in document.reference_data.airports
        if (airport.id in airports and airport.country_code is not None)
    )

    return _RequiredReferences(
        countries=countries,
        cities=cities,
        airports=airports,
        airlines=airlines,
    )


def _normalize_airline_name(name: str) -> str:
    """Normalize airline names for exact identity comparison."""

    return " ".join(name.split()).casefold()


def _airline_codes_are_compatible(
    *,
    source_iata: str | None,
    source_icao: str | None,
    candidate: Airline,
) -> bool:
    """Reject contradictions between available aviation codes."""

    if (
        source_iata is not None
        and candidate.iata_code is not None
        and source_iata != candidate.iata_code
    ):
        return False

    return not (
        source_icao is not None
        and candidate.icao_code is not None
        and source_icao != candidate.icao_code
    )


def _airline_has_matching_code(
    *,
    source_iata: str | None,
    source_icao: str | None,
    candidate: Airline,
) -> bool:
    """Require at least one shared aviation identifier."""

    return (source_iata is not None and source_iata == candidate.iata_code) or (
        source_icao is not None and source_icao == candidate.icao_code
    )


class PersonalImportReferenceResolver:
    """Resolve validated native import documents against local catalogs."""

    def __init__(
        self,
        repository: PersonalImportRepository,
    ) -> None:
        self.repository = repository

    def resolve(
        self,
        document: PersonalExport,
        *,
        include_preferences: bool = False,
    ) -> CatalogResolutionResult:
        """Resolve required catalog references without modifying data.

        The supplied document must have passed document validation.
        """

        required = _collect_required_references(
            document,
            include_preferences=include_preferences,
        )

        issues: list[CatalogResolutionIssue] = []

        countries = self._resolve_countries(
            document,
            required.countries,
            issues,
        )

        cities = self._resolve_cities(
            document,
            required.cities,
            issues,
        )

        airports = self._resolve_airports(
            document,
            required.airports,
            issues,
        )

        airlines = self._resolve_airlines(
            document,
            required.airlines,
            issues,
        )

        return CatalogResolutionResult(
            references=ResolvedCatalogReferences(
                countries=countries,
                cities=cities,
                airports=airports,
                airlines=airlines,
            ),
            issues=tuple(issues),
        )

    def _resolve_countries(
        self,
        document: PersonalExport,
        required: set[str],
        issues: list[CatalogResolutionIssue],
    ) -> dict[str, str]:
        """Resolve countries using their ISO identities."""

        local = self.repository.get_countries(required)

        resolved: dict[str, str] = {}

        for source in document.reference_data.countries:
            if source.code not in required:
                continue

            candidate = local.get(source.code)

            if candidate is None:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.COUNTRY,
                        source_id=source.code,
                        code=CatalogResolutionIssueCode.NOT_FOUND,
                    )
                )
                continue

            if candidate.alpha3_code != source.alpha3_code:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.COUNTRY,
                        source_id=source.code,
                        code=CatalogResolutionIssueCode.IDENTITY_MISMATCH,
                    )
                )
                continue

            resolved[source.code] = candidate.code

        return resolved

    def _resolve_cities(
        self,
        document: PersonalExport,
        required: set[int],
        issues: list[CatalogResolutionIssue],
    ) -> dict[int, int]:
        """Resolve cities using their GeoNames identities."""

        local = self.repository.get_cities(required)

        resolved: dict[int, int] = {}

        for source in document.reference_data.cities:
            if source.id not in required:
                continue

            candidate = local.get(source.id)

            if candidate is None:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.CITY,
                        source_id=source.id,
                        code=CatalogResolutionIssueCode.NOT_FOUND,
                    )
                )
                continue

            if candidate.country_code != source.country_code:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.CITY,
                        source_id=source.id,
                        code=CatalogResolutionIssueCode.IDENTITY_MISMATCH,
                    )
                )
                continue

            resolved[source.id] = candidate.id

        return resolved

    def _resolve_airports(
        self,
        document: PersonalExport,
        required: set[int],
        issues: list[CatalogResolutionIssue],
    ) -> dict[int, int]:
        """Resolve airports using their OurAirports identities."""

        local = self.repository.get_airports(required)

        resolved: dict[int, int] = {}

        for source in document.reference_data.airports:
            if source.id not in required:
                continue

            candidate = local.get(source.id)

            if candidate is None:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.AIRPORT,
                        source_id=source.id,
                        code=CatalogResolutionIssueCode.NOT_FOUND,
                    )
                )
                continue

            if candidate.ident != source.ident:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.AIRPORT,
                        source_id=source.id,
                        code=CatalogResolutionIssueCode.IDENTITY_MISMATCH,
                    )
                )
                continue

            resolved[source.id] = candidate.id

        return resolved

    def _resolve_airlines(
        self,
        document: PersonalExport,
        required: set[int],
        issues: list[CatalogResolutionIssue],
    ) -> dict[int, int]:
        """Resolve airlines without relying on source database IDs."""

        sources = [source for source in document.reference_data.airlines if source.id in required]

        local_by_key = self.repository.get_airlines_by_source_keys(
            source.source_key for source in sources if source.source_key is not None
        )

        fallback_sources = [source for source in sources if source.source_key is None]

        candidates = self.repository.get_airline_candidates(
            iata_codes=(
                source.iata_code for source in fallback_sources if source.iata_code is not None
            ),
            icao_codes=(
                source.icao_code for source in fallback_sources if source.icao_code is not None
            ),
        )

        candidates_by_name: dict[str, list[Airline]] = {}

        for candidate in candidates:
            name = _normalize_airline_name(candidate.name)

            candidates_by_name.setdefault(
                name,
                [],
            ).append(candidate)

        resolved: dict[int, int] = {}

        for source in sources:
            candidate: Airline | None = None
            issue: CatalogResolutionIssueCode | None = None

            if source.source_key is not None:
                candidate = local_by_key.get(source.source_key)

                if candidate is None:
                    issue = CatalogResolutionIssueCode.NOT_FOUND

                elif not _airline_codes_are_compatible(
                    source_iata=source.iata_code,
                    source_icao=source.icao_code,
                    candidate=candidate,
                ):
                    issue = CatalogResolutionIssueCode.IDENTITY_MISMATCH

            elif source.iata_code is None and source.icao_code is None:
                issue = CatalogResolutionIssueCode.INSUFFICIENT_IDENTITY

            else:
                name = _normalize_airline_name(source.name)

                matches = [
                    record
                    for record in candidates_by_name.get(name, [])
                    if (
                        _airline_codes_are_compatible(
                            source_iata=source.iata_code,
                            source_icao=source.icao_code,
                            candidate=record,
                        )
                        and _airline_has_matching_code(
                            source_iata=source.iata_code,
                            source_icao=source.icao_code,
                            candidate=record,
                        )
                    )
                ]

                if not matches:
                    issue = CatalogResolutionIssueCode.NOT_FOUND

                elif len(matches) > 1:
                    issue = CatalogResolutionIssueCode.AMBIGUOUS

                else:
                    candidate = matches[0]

            if issue is not None:
                issues.append(
                    CatalogResolutionIssue(
                        kind=CatalogReferenceKind.AIRLINE,
                        source_id=source.id,
                        code=issue,
                    )
                )
                continue

            if candidate is not None:
                resolved[source.id] = candidate.id

        return resolved
