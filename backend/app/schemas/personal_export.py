"""Versioned schemas for portable personal travel-data exports."""

from datetime import UTC, date, datetime, time
from typing import Annotated, Literal
from uuid import UUID

from pydantic import AfterValidator, BaseModel, ConfigDict


PERSONAL_EXPORT_FORMAT = "beenaround.personal-export"
PERSONAL_EXPORT_SCHEMA_VERSION = 1


def _normalize_utc(value: datetime) -> datetime:
    """Normalize persisted timestamps to UTC.

    SQLite may return timezone-aware database columns as naive
    datetime values. BeenAround stores these timestamps in UTC.
    """

    if value.tzinfo is None:
        return value.replace(tzinfo=UTC)

    return value.astimezone(UTC)


ExportTimestamp = Annotated[
    datetime,
    AfterValidator(_normalize_utc),
]

ExportDatePrecision = Literal["day", "month", "year"]

ExportResidenceDatePrecision = Literal["day", "month"]

ExportFlightStatus = Literal["flown", "planned"]

ExportCabinClass = Literal[
    "economy",
    "premium_economy",
    "business",
    "first",
]


class ExportModel(BaseModel):
    """Base contract for explicitly permitted export fields."""

    model_config = ConfigDict(
        from_attributes=True,
        extra="forbid",
        frozen=True,
        allow_inf_nan=False,
    )


# Reference data


class ExportCountry(ExportModel):
    """Country catalog information required by exported records."""

    code: str
    name: str
    alpha3_code: str
    continent: str


class ExportCity(ExportModel):
    """City catalog information required by exported records."""

    id: int
    country_code: str
    name: str
    ascii_name: str | None
    latitude: float
    longitude: float
    population: int | None
    feature_code: str


class ExportAirport(ExportModel):
    """Airport catalog information required by exported flights."""

    id: int
    ident: str
    iata_code: str | None
    icao_code: str | None
    name: str
    municipality: str | None
    country_code: str | None
    latitude: float | None
    longitude: float | None
    timezone_id: str | None
    type: str
    scheduled_service: bool
    source_country_code: str | None


class ExportAirline(ExportModel):
    """Airline catalog information required by exported flights."""

    id: int
    name: str
    iata_code: str | None
    icao_code: str | None
    callsign: str | None
    country_name: str | None
    source_key: str | None


class ExportReferenceData(ExportModel):
    """Reference catalog subset required by the personal export."""

    countries: list[ExportCountry]
    cities: list[ExportCity]
    airports: list[ExportAirport]
    airlines: list[ExportAirline]


# Personal travel records


class ExportRecord(ExportModel):
    """Common portable identity and historical metadata of personal records.

    The exported ID is stable across accounts and BeenAround instances.
    It does not necessarily match the internal database primary key.
    """

    id: UUID
    created_at: ExportTimestamp
    updated_at: ExportTimestamp


class ExportCountryVisit(ExportRecord):
    """A personal country visit with its original date precision."""

    country_code: str
    started_on: date
    ended_on: date
    started_on_precision: ExportDatePrecision
    ended_on_precision: ExportDatePrecision


class ExportCityVisit(ExportRecord):
    """A personal city visit and its optional country visit association."""

    city_id: int
    country_visit_id: UUID | None
    started_on: date
    ended_on: date
    started_on_precision: ExportDatePrecision
    ended_on_precision: ExportDatePrecision


class ExportFlight(ExportRecord):
    """A personal flight preserving persisted aviation information."""

    departure_airport_id: int
    arrival_airport_id: int
    airline_id: int | None
    airline_name: str | None
    flight_number: str | None
    departure_on: date
    departure_time: time | None
    arrival_on: date | None
    arrival_time: time | None
    status: str
    aircraft_type: str | None
    aircraft_registration: str | None
    seat: str | None
    cabin_class: str | None
    notes: str | None


class ExportTrip(ExportRecord):
    """A personal trip independent of its associated travel records."""

    name: str
    description: str | None
    started_on: date | None
    started_on_precision: ExportDatePrecision | None
    ended_on: date | None
    ended_on_precision: ExportDatePrecision | None


class ExportResidence(ExportRecord):
    """A personal residence with its original temporal precision."""

    country_code: str
    city_id: int | None
    started_on: date
    ended_on: date
    started_on_precision: ExportResidenceDatePrecision
    ended_on_precision: ExportResidenceDatePrecision
    note: str | None


class ExportWishlistEntry(ExportRecord):
    """A personal wishlist destination."""

    country_code: str | None
    city_id: int | None
    note: str | None


# Trip associations


class ExportTripCountryVisit(ExportModel):
    """Association between an exported trip and country visit."""

    trip_id: UUID
    country_visit_id: UUID


class ExportTripCityVisit(ExportModel):
    """Association between an exported trip and city visit."""

    trip_id: UUID
    city_visit_id: UUID


class ExportTripFlight(ExportModel):
    """Association between an exported trip and flight."""

    trip_id: UUID
    flight_id: UUID


class ExportTripAssociations(ExportModel):
    """Relationships between independently exported travel records."""

    country_visits: list[ExportTripCountryVisit]
    city_visits: list[ExportTripCityVisit]
    flights: list[ExportTripFlight]


# Personal preferences


class ExportPreferences(ExportModel):
    """Effective personal preferences at the time of export."""

    appearance: Literal["dark", "light", "system"]
    language: Literal["en"]
    distance_unit: Literal["km", "mi"]
    country_counting_system: Literal[
        "un195",
        "un197",
        "all_territories",
    ]


class ExportContinentOverride(ExportModel):
    """An explicitly customized personal continent assignment."""

    country_code: str
    continent: str


# Export document


class ExportPersonalData(ExportModel):
    """Complete personal travel history and configuration."""

    country_visits: list[ExportCountryVisit]
    city_visits: list[ExportCityVisit]
    flights: list[ExportFlight]
    trips: list[ExportTrip]
    residences: list[ExportResidence]
    wishlist_entries: list[ExportWishlistEntry]
    trip_associations: ExportTripAssociations
    preferences: ExportPreferences
    continent_overrides: list[ExportContinentOverride]


class PersonalExport(ExportModel):
    """Version 1 of the BeenAround personal export document."""

    format: Literal["beenaround.personal-export"]
    schema_version: Literal[1]
    exported_at: ExportTimestamp
    reference_data: ExportReferenceData
    data: ExportPersonalData
