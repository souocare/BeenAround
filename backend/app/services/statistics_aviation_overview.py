"""Read-only aviation overview aggregation."""

from uuid import UUID
from dataclasses import dataclass

from sqlalchemy.orm import aliased
from sqlalchemy import distinct, func, select, union
from sqlalchemy.orm import Session

from app.models.airline import Airline
from app.models.flight import Flight
from app.models.airport import Airport
from app.schemas.statistics_aviation_overview import (
    AviationOverviewResponse,
)
from app.services.statistics_aviation_queries import (
    airline_display_name,
    normalized_airline_name,
)
from app.services.flight_time import calculate_flight_timing


def count_airports_used(
    *,
    session: Session,
    user_id: UUID,
) -> int:
    """Count distinct airports in completed flights."""

    airport_ids = union(
        select(
            Flight.departure_airport_id.label("airport_id"),
        ).where(
            Flight.user_id == user_id,
            Flight.status == "flown",
        ),
        select(
            Flight.arrival_airport_id.label("airport_id"),
        ).where(
            Flight.user_id == user_id,
            Flight.status == "flown",
        ),
    ).subquery()

    return session.scalar(select(func.count()).select_from(airport_ids)) or 0


def count_airlines_flown(
    *,
    session: Session,
    user_id: UUID,
) -> int:
    """Count distinct identified airlines in completed flights."""

    airline_name = airline_display_name()
    normalized_name = normalized_airline_name()

    statement = (
        select(func.count(distinct(normalized_name)))
        .select_from(Flight)
        .outerjoin(
            Airline,
            Flight.airline_id == Airline.id,
        )
        .where(
            Flight.user_id == user_id,
            Flight.status == "flown",
            airline_name.is_not(None),
            airline_name != "",
        )
    )

    return session.scalar(statement) or 0


def count_routes_flown(
    *,
    session: Session,
    user_id: UUID,
) -> int:
    """Count distinct airport pairs regardless of direction."""

    rows = session.execute(
        select(
            Flight.departure_airport_id,
            Flight.arrival_airport_id,
        ).where(
            Flight.user_id == user_id,
            Flight.status == "flown",
        )
    ).all()

    routes = {
        (
            min(departure_id, arrival_id),
            max(departure_id, arrival_id),
        )
        for departure_id, arrival_id in rows
    }

    return len(routes)


@dataclass(frozen=True)
class FlightTimeSummary:
    """Aggregated duration of completed flights with valid schedules."""

    total_minutes: int
    flights_with_duration: int


def calculate_total_flight_time(
    *,
    session: Session,
    user_id: UUID,
) -> FlightTimeSummary:
    """Sum valid elapsed durations of the user's completed flights.

    Flight schedules use airport-local wall-clock times.

    Durations are calculated through the existing timezone-aware
    flight timing service.

    Missing, ambiguous, nonexistent or inconsistent schedules
    do not contribute to the total.
    """

    departure_airport = aliased(Airport)
    arrival_airport = aliased(Airport)

    rows = session.execute(
        select(
            Flight.departure_on,
            Flight.departure_time,
            Flight.arrival_on,
            Flight.arrival_time,
            departure_airport.timezone_id.label("departure_timezone_id"),
            arrival_airport.timezone_id.label("arrival_timezone_id"),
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
    ).all()

    total_minutes = 0
    flights_with_duration = 0

    for row in rows:
        timing = calculate_flight_timing(
            departure_on=row.departure_on.isoformat(),
            departure_time=(
                row.departure_time.isoformat() if row.departure_time is not None else None
            ),
            departure_timezone_id=row.departure_timezone_id,
            arrival_on=(row.arrival_on.isoformat() if row.arrival_on is not None else None),
            arrival_time=(row.arrival_time.isoformat() if row.arrival_time is not None else None),
            arrival_timezone_id=row.arrival_timezone_id,
        )

        duration = timing.duration_minutes

        if duration is None:
            continue

        total_minutes += duration
        flights_with_duration += 1

    return FlightTimeSummary(
        total_minutes=total_minutes,
        flights_with_duration=flights_with_duration,
    )


def get_aviation_overview(
    *,
    session: Session,
    user_id: UUID,
) -> AviationOverviewResponse:
    """Return additional aviation statistics for one user.

    Only completed flights contribute.

    Flights, distance and distance coverage are already provided
    by the shared Statistics Overview endpoint.
    """

    flight_time = calculate_total_flight_time(
        session=session,
        user_id=user_id,
    )

    return AviationOverviewResponse(
        airports_used=count_airports_used(
            session=session,
            user_id=user_id,
        ),
        airlines_flown=count_airlines_flown(
            session=session,
            user_id=user_id,
        ),
        routes_flown=count_routes_flown(
            session=session,
            user_id=user_id,
        ),
        flight_time_minutes=flight_time.total_minutes,
        flights_with_duration=flight_time.flights_with_duration,
    )
