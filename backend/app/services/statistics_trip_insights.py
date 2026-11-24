"""Read-only personal Trip organization insights."""

from decimal import Decimal, ROUND_HALF_UP
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.trip import Trip

from app.schemas.statistics_trip_insights import (
    TripInsightsResponse,
)

from app.services.statistics_trip_association_records import (
    get_trip_country_codes_by_trip,
    get_trip_flight_ids_by_trip,
)


def _average(
    *,
    total: int,
    count: int,
) -> float:
    """Calculate a non-negative average rounded to two decimals."""

    if count == 0:
        return 0.0

    result = (Decimal(total) / Decimal(count)).quantize(
        Decimal("0.01"),
        rounding=ROUND_HALF_UP,
    )

    return float(result)


def get_trip_insights(
    *,
    session: Session,
    user_id: UUID,
) -> TripInsightsResponse:
    """Calculate organization insights for one user's Trips.

    Countries are counted distinctly within each Trip.

    Flight averages include planned and completed flights.

    Completed-flight Trip counts include only Trips with
    at least one explicitly associated flown flight.

    All averages use the user's total Trip count.
    """

    # ---------------------------------------------------------
    # 1. Fetch user-owned Trips
    # ---------------------------------------------------------

    trip_rows = session.execute(
        select(
            Trip.id,
            Trip.started_on,
            Trip.ended_on,
        ).where(
            Trip.user_id == user_id,
        )
    ).all()

    total_trips = len(trip_rows)

    # ---------------------------------------------------------
    # 2. Handle users without Trips
    # ---------------------------------------------------------

    if total_trips == 0:
        return TripInsightsResponse(
            average_countries_per_trip=0.0,
            average_flights_per_trip=0.0,
            trips_without_dates=0,
            trips_with_completed_flights=0,
        )

    # ---------------------------------------------------------
    # 3. Trips without any recorded dates
    # ---------------------------------------------------------

    trips_without_dates = sum(
        1 for _, started_on, ended_on in trip_rows if started_on is None and ended_on is None
    )

    # ---------------------------------------------------------
    # 4. Distinct associated countries per Trip
    # ---------------------------------------------------------

    countries_by_trip = get_trip_country_codes_by_trip(
        session=session,
        user_id=user_id,
    )

    total_country_associations = sum(
        len(country_codes) for country_codes in countries_by_trip.values()
    )

    # ---------------------------------------------------------
    # 5. All explicitly associated flights per Trip
    # ---------------------------------------------------------

    flights_by_trip = get_trip_flight_ids_by_trip(
        session=session,
        user_id=user_id,
    )

    total_flight_associations = sum(len(flight_ids) for flight_ids in flights_by_trip.values())

    # ---------------------------------------------------------
    # 6. Trips with at least one completed flight
    # ---------------------------------------------------------

    completed_flights_by_trip = get_trip_flight_ids_by_trip(
        session=session,
        user_id=user_id,
        flown_only=True,
    )

    trips_with_completed_flights = len(completed_flights_by_trip)

    # ---------------------------------------------------------
    # 7. Build response
    # ---------------------------------------------------------

    return TripInsightsResponse(
        average_countries_per_trip=_average(
            total=total_country_associations,
            count=total_trips,
        ),
        average_flights_per_trip=_average(
            total=total_flight_associations,
            count=total_trips,
        ),
        trips_without_dates=trips_without_dates,
        trips_with_completed_flights=trips_with_completed_flights,
    )
