"""Validate native personal import documents without database access."""

from collections.abc import Callable, Hashable, Sequence
from typing import TypeVar

from pydantic import BaseModel, ValidationError

from app.domain.city_country_visit_association import (
    VisitDateRange,
    validate_city_country_association,
)
from app.domain.residences import validate_residence_destination
from app.domain.visit_dates import DatePrecision
from app.schemas.city_visits import CityVisitCreate
from app.schemas.country_visits import CountryVisitCreate
from app.schemas.flights import FlightCreate
from app.schemas.personal_export import (
    ExportCityVisit,
    ExportCountryVisit,
    ExportRecord,
    PersonalExport,
)
from app.schemas.personal_import import PersonalImportDocumentError
from app.schemas.residences import ResidenceCreate
from app.schemas.trips import TripCreate
from app.schemas.wishlist_entries import WishlistEntryCreate
from app.services.continent_assignment_policy import (
    validate_continent_assignment,
)


RecordType = TypeVar("RecordType")
KeyType = TypeVar("KeyType", bound=Hashable)

_RECORD_METADATA_FIELDS = {
    "id",
    "created_at",
    "updated_at",
}


def _index_unique(
    records: Sequence[RecordType],
    *,
    key: Callable[[RecordType], KeyType],
    collection: str,
) -> dict[KeyType, RecordType]:
    """Index records while rejecting duplicate identities."""

    indexed: dict[KeyType, RecordType] = {}

    for record in records:
        identity = key(record)

        if identity in indexed:
            raise PersonalImportDocumentError(f"Duplicate identity in {collection}.")

        indexed[identity] = record

    return indexed


def _validate_record(
    record: ExportRecord,
    *,
    schema: type[BaseModel],
    collection: str,
    index: int,
) -> None:
    """Reuse creation rules without modifying the imported record."""

    original = record.model_dump(
        exclude=_RECORD_METADATA_FIELDS,
    )

    try:
        validated = schema.model_validate(original)
    except ValidationError:
        raise PersonalImportDocumentError(
            f"Invalid record in {collection} at index {index}."
        ) from None

    normalized = validated.model_dump(
        include=set(original),
    )

    if normalized != original:
        raise PersonalImportDocumentError(f"Non-canonical record in {collection} at index {index}.")


def _validate_records(
    records: Sequence[ExportRecord],
    *,
    schema: type[BaseModel],
    collection: str,
) -> None:
    """Validate every record in a personal collection."""

    for index, record in enumerate(records):
        _validate_record(
            record,
            schema=schema,
            collection=collection,
            index=index,
        )


def _visit_date_range(
    visit: ExportCountryVisit | ExportCityVisit,
) -> VisitDateRange:
    """Build the domain representation of an exported visit range."""

    return VisitDateRange(
        started_on=visit.started_on,
        started_on_precision=DatePrecision(
            visit.started_on_precision,
        ),
        ended_on=visit.ended_on,
        ended_on_precision=DatePrecision(
            visit.ended_on_precision,
        ),
    )


def _validate_reference_identities(
    document: PersonalExport,
) -> None:
    """Validate identities and basic integrity of source catalog records."""

    references = document.reference_data

    countries = _index_unique(
        references.countries,
        key=lambda record: record.code,
        collection="reference countries",
    )

    _index_unique(
        references.cities,
        key=lambda record: record.id,
        collection="reference cities",
    )

    _index_unique(
        references.airports,
        key=lambda record: record.id,
        collection="reference airports",
    )

    _index_unique(
        references.airports,
        key=lambda record: record.ident,
        collection="reference airport identifiers",
    )

    _index_unique(
        references.airlines,
        key=lambda record: record.id,
        collection="reference airlines",
    )

    _index_unique(
        [record for record in references.airlines if record.source_key is not None],
        key=lambda record: record.source_key,
        collection="reference airline source keys",
    )

    for country in references.countries:
        if (
            len(country.code) != 2
            or not country.code.isascii()
            or not country.code.isalpha()
            or country.code != country.code.upper()
        ):
            raise PersonalImportDocumentError("Invalid reference country code.")

    for city in references.cities:
        if city.id <= 0:
            raise PersonalImportDocumentError("Invalid reference city identity.")

        if city.country_code not in countries:
            raise PersonalImportDocumentError("Missing country reference for a city.")

        if not (-90 <= city.latitude <= 90 and -180 <= city.longitude <= 180):
            raise PersonalImportDocumentError("Invalid reference city coordinates.")

        if city.population is not None and city.population < 0:
            raise PersonalImportDocumentError("Invalid reference city population.")

    for airport in references.airports:
        if airport.id <= 0 or not airport.ident.strip():
            raise PersonalImportDocumentError("Invalid reference airport identity.")

        if airport.country_code is not None and airport.country_code not in countries:
            raise PersonalImportDocumentError("Missing country reference for an airport.")

        if airport.latitude is not None and not -90 <= airport.latitude <= 90:
            raise PersonalImportDocumentError("Invalid reference airport latitude.")

        if airport.longitude is not None and not -180 <= airport.longitude <= 180:
            raise PersonalImportDocumentError("Invalid reference airport longitude.")

    for airline in references.airlines:
        if airline.id <= 0:
            raise PersonalImportDocumentError("Invalid reference airline identity.")

        if airline.source_key is not None and not airline.source_key.strip():
            raise PersonalImportDocumentError("Invalid reference airline source key.")


def _validate_personal_records(
    document: PersonalExport,
) -> None:
    """Validate personal records using existing creation contracts."""

    data = document.data

    _validate_records(
        data.country_visits,
        schema=CountryVisitCreate,
        collection="country visits",
    )

    _validate_records(
        data.city_visits,
        schema=CityVisitCreate,
        collection="city visits",
    )

    _validate_records(
        data.flights,
        schema=FlightCreate,
        collection="flights",
    )

    _validate_records(
        data.trips,
        schema=TripCreate,
        collection="trips",
    )

    _validate_records(
        data.residences,
        schema=ResidenceCreate,
        collection="residences",
    )

    _validate_records(
        data.wishlist_entries,
        schema=WishlistEntryCreate,
        collection="wishlist entries",
    )


def _validate_personal_relationships(
    document: PersonalExport,
) -> None:
    """Validate personal identities and document-local relationships."""

    data = document.data

    country_visits = _index_unique(
        data.country_visits,
        key=lambda record: record.id,
        collection="country visits",
    )

    city_visits = _index_unique(
        data.city_visits,
        key=lambda record: record.id,
        collection="city visits",
    )

    flights = _index_unique(
        data.flights,
        key=lambda record: record.id,
        collection="flights",
    )

    trips = _index_unique(
        data.trips,
        key=lambda record: record.id,
        collection="trips",
    )

    _index_unique(
        data.residences,
        key=lambda record: record.id,
        collection="residences",
    )

    _index_unique(
        data.wishlist_entries,
        key=lambda record: record.id,
        collection="wishlist entries",
    )

    _index_unique(
        data.wishlist_entries,
        key=lambda record: (
            record.country_code,
            record.city_id,
        ),
        collection="wishlist destinations",
    )

    for visit in data.city_visits:
        if visit.country_visit_id is not None and visit.country_visit_id not in country_visits:
            raise PersonalImportDocumentError("Missing country visit referenced by a city visit.")

    associations = data.trip_associations

    _index_unique(
        associations.country_visits,
        key=lambda record: (
            record.trip_id,
            record.country_visit_id,
        ),
        collection="trip country visit associations",
    )

    _index_unique(
        associations.city_visits,
        key=lambda record: (
            record.trip_id,
            record.city_visit_id,
        ),
        collection="trip city visit associations",
    )

    _index_unique(
        associations.flights,
        key=lambda record: (
            record.trip_id,
            record.flight_id,
        ),
        collection="trip flight associations",
    )

    for association in associations.country_visits:
        if association.trip_id not in trips or association.country_visit_id not in country_visits:
            raise PersonalImportDocumentError("Invalid trip country visit association.")

    for association in associations.city_visits:
        if association.trip_id not in trips or association.city_visit_id not in city_visits:
            raise PersonalImportDocumentError("Invalid trip city visit association.")

    for association in associations.flights:
        if association.trip_id not in trips or association.flight_id not in flights:
            raise PersonalImportDocumentError("Invalid trip flight association.")


def _validate_catalog_relationships(
    document: PersonalExport,
) -> None:
    """Validate relationships against the document's source catalog."""

    data = document.data
    references = document.reference_data

    countries = {record.code: record for record in references.countries}

    cities = {record.id: record for record in references.cities}

    airports = {record.id: record for record in references.airports}

    airlines = {record.id: record for record in references.airlines}

    country_visits = {record.id: record for record in data.country_visits}

    for visit in data.country_visits:
        if visit.country_code not in countries:
            raise PersonalImportDocumentError("Missing country reference for a country visit.")

    for visit in data.city_visits:
        city = cities.get(visit.city_id)

        if city is None:
            raise PersonalImportDocumentError("Missing city reference for a city visit.")

        if visit.country_visit_id is None:
            continue

        country_visit = country_visits[visit.country_visit_id]

        try:
            validate_city_country_association(
                city_country_code=city.country_code,
                country_visit_country_code=country_visit.country_code,
                city_dates=_visit_date_range(visit),
                country_dates=_visit_date_range(country_visit),
            )
        except ValueError:
            raise PersonalImportDocumentError(
                "Invalid city-to-country visit relationship."
            ) from None

    for flight in data.flights:
        if flight.departure_airport_id not in airports or flight.arrival_airport_id not in airports:
            raise PersonalImportDocumentError("Missing airport reference for a flight.")

        if flight.airline_id is not None and flight.airline_id not in airlines:
            raise PersonalImportDocumentError("Missing airline reference for a flight.")

    for residence in data.residences:
        if residence.country_code not in countries:
            raise PersonalImportDocumentError("Missing country reference for a residence.")

        if residence.city_id is None:
            continue

        city = cities.get(residence.city_id)

        if city is None:
            raise PersonalImportDocumentError("Missing city reference for a residence.")

        try:
            validate_residence_destination(
                country_code=residence.country_code,
                city_country_code=city.country_code,
            )
        except ValueError:
            raise PersonalImportDocumentError("Invalid residence destination.") from None

    for entry in data.wishlist_entries:
        if entry.country_code is not None and entry.country_code not in countries:
            raise PersonalImportDocumentError("Missing country reference for a wishlist entry.")

        if entry.city_id is not None and entry.city_id not in cities:
            raise PersonalImportDocumentError("Missing city reference for a wishlist entry.")


def _validate_continent_overrides(
    document: PersonalExport,
) -> None:
    """Validate personal continent overrides against current policy."""

    overrides = document.data.continent_overrides

    _index_unique(
        overrides,
        key=lambda record: record.country_code,
        collection="continent overrides",
    )

    country_codes = {record.code for record in document.reference_data.countries}

    for override in overrides:
        if override.country_code not in country_codes:
            raise PersonalImportDocumentError("Missing country reference for a continent override.")

        try:
            validate_continent_assignment(
                country_code=override.country_code,
                continent=override.continent,
            )
        except ValueError:
            raise PersonalImportDocumentError("Invalid continent override.") from None


def validate_personal_import(
    document: PersonalExport,
) -> None:
    """Validate the complete logical state of a native import document.

    This operation is deterministic and does not access the database.

    Source catalog relationships are validated here. Resolution against
    the destination instance is performed separately.

    Residence overlap decisions and conflicts with existing personal
    records are deferred to import planning.
    """

    _validate_reference_identities(document)
    _validate_personal_records(document)
    _validate_personal_relationships(document)
    _validate_catalog_relationships(document)
    _validate_continent_overrides(document)
