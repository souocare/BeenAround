"""Response schemas for personal Trip records."""

from datetime import date
from uuid import UUID

from pydantic import BaseModel, Field


class TripDurationRecordResponse(BaseModel):
    """A Trip selected by its exact recorded duration."""

    trip_id: UUID
    trip_name: str

    started_on: date
    ended_on: date

    duration_days: int = Field(ge=1)


class TripCountryRecordResponse(BaseModel):
    """Trip with the most distinct associated visited countries."""

    trip_id: UUID
    trip_name: str

    started_on: date | None = None
    started_on_precision: str | None = None

    country_count: int = Field(ge=1)


class TripFlightRecordResponse(BaseModel):
    """Trip with the most explicitly associated completed flights."""

    trip_id: UUID
    trip_name: str

    started_on: date | None = None
    started_on_precision: str | None = None

    flight_count: int = Field(ge=1)


class TripRecordsResponse(BaseModel):
    """Personal Trip records selected using independent criteria."""

    longest_trip: TripDurationRecordResponse | None = None
    shortest_trip: TripDurationRecordResponse | None = None

    most_countries_trip: TripCountryRecordResponse | None = None
    most_flown_flights_trip: TripFlightRecordResponse | None = None
