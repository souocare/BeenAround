"""Response schemas for personal aviation flight records."""

from datetime import date
from uuid import UUID

from pydantic import BaseModel, Field

from app.schemas.statistics_aviation_rankings import (
    AviationAirportDestination,
)


class AviationDistanceFlightRecord(BaseModel):
    """A completed flight selected by estimated geographic distance."""

    flight_id: UUID
    departure_on: date

    departure_airport: AviationAirportDestination
    arrival_airport: AviationAirportDestination

    distance_km: float = Field(ge=0)


class AviationDurationFlightRecord(BaseModel):
    """A completed flight selected by timezone-aware elapsed duration."""

    flight_id: UUID
    departure_on: date

    departure_airport: AviationAirportDestination
    arrival_airport: AviationAirportDestination

    duration_minutes: int = Field(ge=0)


class AviationFlightRecordsResponse(BaseModel):
    """Longest and shortest distance and duration flight records."""

    longest_flight: AviationDistanceFlightRecord | None = None
    shortest_flight: AviationDistanceFlightRecord | None = None

    longest_flight_time: AviationDurationFlightRecord | None = None
    shortest_flight_time: AviationDurationFlightRecord | None = None
