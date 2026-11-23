"""Shared selection of personal aviation flight records.

Only completed flights contribute.

Distance records use great-circle estimates between airport
coordinates, not the actual flown route.
"""

from dataclasses import dataclass
from datetime import date
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session, aliased

from app.domain.geographic_distance import great_circle_distance_km
from app.models.airport import Airport
from app.models.flight import Flight
from app.services.flight_time import calculate_flight_timing
from app.schemas.statistics_aviation_rankings import (
    AviationAirportDestination,
)


from app.schemas.statistics_aviation_records import (
    AviationDistanceFlightRecord,
    AviationDurationFlightRecord,
    AviationFlightRecordsResponse,
)


@dataclass(frozen=True)
class DistanceFlightRecord:
    """A completed flight with a calculable geographic distance."""

    flight_id: UUID
    departure_on: date

    departure_airport_id: int
    departure_airport_name: str
    departure_airport_code: str
    departure_country_code: str | None

    arrival_airport_id: int
    arrival_airport_name: str
    arrival_airport_code: str
    arrival_country_code: str | None

    # Keep the full calculated precision for comparisons.
    distance_km: float


@dataclass(frozen=True)
class DistanceFlightRecords:
    """Longest and shortest eligible flights for one user."""

    longest: DistanceFlightRecord | None
    shortest: DistanceFlightRecord | None


def _airport_code(airport: Airport) -> str:
    """Return the best available airport identifier."""

    return airport.iata_code or airport.icao_code or airport.ident


def get_distance_flight_records(
    *,
    session: Session,
    user_id: UUID,
) -> DistanceFlightRecords:
    """Find longest and shortest completed flights.

    Flights without coordinates are excluded.

    Ties are resolved by earliest departure date, followed by
    the flight UUID.

    Comparisons use unrounded geographic distances.
    """

    departure_airport = aliased(Airport)
    arrival_airport = aliased(Airport)

    statement = (
        select(
            Flight.id,
            Flight.departure_on,
            departure_airport,
            arrival_airport,
        )
        .select_from(Flight)
        .join(
            departure_airport,
            Flight.departure_airport_id == departure_airport.id,
        )
        .join(
            arrival_airport,
            Flight.arrival_airport_id == arrival_airport.id,
        )
        .where(
            Flight.user_id == user_id,
            Flight.status == "flown",
            departure_airport.latitude.is_not(None),
            departure_airport.longitude.is_not(None),
            arrival_airport.latitude.is_not(None),
            arrival_airport.longitude.is_not(None),
        )
    )

    rows = session.execute(statement).all()

    records: list[DistanceFlightRecord] = []

    for flight_id, departure_on, departure, arrival in rows:
        # The SQL query guarantees these values are present.
        assert departure.latitude is not None
        assert departure.longitude is not None

        assert arrival.latitude is not None
        assert arrival.longitude is not None

        distance = great_circle_distance_km(
            start_latitude=departure.latitude,
            start_longitude=departure.longitude,
            end_latitude=arrival.latitude,
            end_longitude=arrival.longitude,
        )

        records.append(
            DistanceFlightRecord(
                flight_id=flight_id,
                departure_on=departure_on,
                departure_airport_id=departure.id,
                departure_airport_name=departure.name,
                departure_airport_code=_airport_code(departure),
                departure_country_code=departure.country_code,
                arrival_airport_id=arrival.id,
                arrival_airport_name=arrival.name,
                arrival_airport_code=_airport_code(arrival),
                arrival_country_code=arrival.country_code,
                distance_km=distance,
            )
        )

    if not records:
        return DistanceFlightRecords(
            longest=None,
            shortest=None,
        )

    longest = min(
        records,
        key=lambda record: (
            -record.distance_km,
            record.departure_on,
            str(record.flight_id),
        ),
    )

    shortest = min(
        records,
        key=lambda record: (
            record.distance_km,
            record.departure_on,
            str(record.flight_id),
        ),
    )

    return DistanceFlightRecords(
        longest=longest,
        shortest=shortest,
    )


@dataclass(frozen=True)
class DurationFlightRecord:
    """A completed flight with a valid timezone-aware duration."""

    flight_id: UUID
    departure_on: date

    departure_airport_id: int
    departure_airport_name: str
    departure_airport_code: str
    departure_country_code: str | None

    arrival_airport_id: int
    arrival_airport_name: str
    arrival_airport_code: str
    arrival_country_code: str | None

    duration_minutes: int


@dataclass(frozen=True)
class DurationFlightRecords:
    """Longest and shortest eligible flight durations for one user."""

    longest: DurationFlightRecord | None
    shortest: DurationFlightRecord | None


def get_duration_flight_records(
    *,
    session: Session,
    user_id: UUID,
) -> DurationFlightRecords:
    """Find the longest and shortest valid completed-flight durations.

    Uses the existing timezone-aware flight timing service.

    Missing, ambiguous, nonexistent and inconsistent local schedules
    cannot contribute to duration records.

    Ties are resolved by earliest departure date and flight UUID.
    """

    departure_airport = aliased(Airport)
    arrival_airport = aliased(Airport)

    statement = (
        select(
            Flight.id,
            Flight.departure_on,
            Flight.departure_time,
            Flight.arrival_on,
            Flight.arrival_time,
            departure_airport,
            arrival_airport,
        )
        .select_from(Flight)
        .join(
            departure_airport,
            Flight.departure_airport_id == departure_airport.id,
        )
        .join(
            arrival_airport,
            Flight.arrival_airport_id == arrival_airport.id,
        )
        .where(
            Flight.user_id == user_id,
            Flight.status == "flown",
        )
    )

    rows = session.execute(statement).all()

    records: list[DurationFlightRecord] = []

    for (
        flight_id,
        departure_on,
        departure_time,
        arrival_on,
        arrival_time,
        departure,
        arrival,
    ) in rows:
        timing = calculate_flight_timing(
            departure_on=departure_on.isoformat(),
            departure_time=(departure_time.isoformat() if departure_time is not None else None),
            departure_timezone_id=departure.timezone_id,
            arrival_on=(arrival_on.isoformat() if arrival_on is not None else None),
            arrival_time=(arrival_time.isoformat() if arrival_time is not None else None),
            arrival_timezone_id=arrival.timezone_id,
        )

        duration = timing.duration_minutes

        if duration is None:
            continue

        records.append(
            DurationFlightRecord(
                flight_id=flight_id,
                departure_on=departure_on,
                departure_airport_id=departure.id,
                departure_airport_name=departure.name,
                departure_airport_code=_airport_code(departure),
                departure_country_code=departure.country_code,
                arrival_airport_id=arrival.id,
                arrival_airport_name=arrival.name,
                arrival_airport_code=_airport_code(arrival),
                arrival_country_code=arrival.country_code,
                duration_minutes=duration,
            )
        )

    if not records:
        return DurationFlightRecords(
            longest=None,
            shortest=None,
        )

    longest = min(
        records,
        key=lambda record: (
            -record.duration_minutes,
            record.departure_on,
            str(record.flight_id),
        ),
    )

    shortest = min(
        records,
        key=lambda record: (
            record.duration_minutes,
            record.departure_on,
            str(record.flight_id),
        ),
    )

    return DurationFlightRecords(
        longest=longest,
        shortest=shortest,
    )


def _distance_record_response(
    record: DistanceFlightRecord | None,
) -> AviationDistanceFlightRecord | None:
    """Convert an internal distance record to its public API representation."""

    if record is None:
        return None

    return AviationDistanceFlightRecord(
        flight_id=record.flight_id,
        departure_on=record.departure_on,
        departure_airport=AviationAirportDestination(
            airport_id=record.departure_airport_id,
            airport_name=record.departure_airport_name,
            airport_code=record.departure_airport_code,
            country_code=record.departure_country_code,
        ),
        arrival_airport=AviationAirportDestination(
            airport_id=record.arrival_airport_id,
            airport_name=record.arrival_airport_name,
            airport_code=record.arrival_airport_code,
            country_code=record.arrival_country_code,
        ),
        distance_km=round(record.distance_km, 1),
    )


def _duration_record_response(
    record: DurationFlightRecord | None,
) -> AviationDurationFlightRecord | None:
    """Convert an internal duration record to its public API representation."""

    if record is None:
        return None

    return AviationDurationFlightRecord(
        flight_id=record.flight_id,
        departure_on=record.departure_on,
        departure_airport=AviationAirportDestination(
            airport_id=record.departure_airport_id,
            airport_name=record.departure_airport_name,
            airport_code=record.departure_airport_code,
            country_code=record.departure_country_code,
        ),
        arrival_airport=AviationAirportDestination(
            airport_id=record.arrival_airport_id,
            airport_name=record.arrival_airport_name,
            airport_code=record.arrival_airport_code,
            country_code=record.arrival_country_code,
        ),
        duration_minutes=record.duration_minutes,
    )


def get_aviation_flight_records(
    *,
    session: Session,
    user_id: UUID,
) -> AviationFlightRecordsResponse:
    """Return personal distance and duration flight records."""

    distance_records = get_distance_flight_records(
        session=session,
        user_id=user_id,
    )

    duration_records = get_duration_flight_records(
        session=session,
        user_id=user_id,
    )

    return AviationFlightRecordsResponse(
        longest_flight=_distance_record_response(
            distance_records.longest,
        ),
        shortest_flight=_distance_record_response(
            distance_records.shortest,
        ),
        longest_flight_time=_duration_record_response(
            duration_records.longest,
        ),
        shortest_flight_time=_duration_record_response(
            duration_records.shortest,
        ),
    )
