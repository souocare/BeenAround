"""Shared annual aggregation of completed flights.

Flights are assigned to their recorded departure year.

Geographic distances are great-circle estimates between
airport coordinates, not actual flown distances.
"""

from dataclasses import dataclass
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session, aliased

from app.domain.geographic_distance import great_circle_distance_km
from app.models.airport import Airport
from app.models.flight import Flight


@dataclass(frozen=True)
class AnnualFlightActivity:
    """Completed-flight activity for one calendar year."""

    year: int
    flights: int
    distance_km: float
    flights_with_distance: int


def get_annual_flight_activity(
    *,
    session: Session,
    user_id: UUID,
) -> list[AnnualFlightActivity]:
    """Aggregate completed flights by departure year.

    Flights without complete airport coordinates still
    contribute to annual flight counts.

    All calculations are scoped to the provided user.
    """

    departure_airport = aliased(Airport)
    arrival_airport = aliased(Airport)

    rows = session.execute(
        select(
            Flight.departure_on,
            departure_airport.latitude,
            departure_airport.longitude,
            arrival_airport.latitude,
            arrival_airport.longitude,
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

    flights_by_year: dict[int, int] = {}
    distances_by_year: dict[int, float] = {}
    coverage_by_year: dict[int, int] = {}

    for (
        departure_on,
        departure_latitude,
        departure_longitude,
        arrival_latitude,
        arrival_longitude,
    ) in rows:
        year = departure_on.year

        flights_by_year[year] = flights_by_year.get(year, 0) + 1

        coordinates = (
            departure_latitude,
            departure_longitude,
            arrival_latitude,
            arrival_longitude,
        )

        if any(value is None for value in coordinates):
            continue

        distance = great_circle_distance_km(
            start_latitude=departure_latitude,
            start_longitude=departure_longitude,
            end_latitude=arrival_latitude,
            end_longitude=arrival_longitude,
        )

        distances_by_year[year] = distances_by_year.get(year, 0.0) + distance

        coverage_by_year[year] = coverage_by_year.get(year, 0) + 1

    return [
        AnnualFlightActivity(
            year=year,
            flights=flights_by_year[year],
            distance_km=distances_by_year.get(year, 0.0),
            flights_with_distance=coverage_by_year.get(year, 0),
        )
        for year in sorted(flights_by_year, reverse=True)
    ]
