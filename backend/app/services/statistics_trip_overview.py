"""Read-only personal Trip overview statistics."""

from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country_visit import CountryVisit
from app.models.flight import Flight
from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight

from app.schemas.statistics_trip_overview import (
    TripStatisticsOverviewResponse,
)


def get_trip_statistics_overview(
    *,
    session: Session,
    user_id: UUID,
) -> TripStatisticsOverviewResponse:
    """Calculate organization statistics for one user's Trips.

    Only explicitly associated country and city visits
    contribute to country coverage.

    Flight associations include both planned and completed
    flights because this endpoint measures Trip organization.
    """

    # ---------------------------------------------------------
    # 1. Owned Trips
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

    dated_trips = sum(
        1 for _, started_on, ended_on in trip_rows if started_on is not None or ended_on is not None
    )

    # ---------------------------------------------------------
    # 2. Countries from associated country visits
    # ---------------------------------------------------------

    country_codes = set(
        session.scalars(
            select(CountryVisit.country_code)
            .select_from(TripCountryVisit)
            .join(
                Trip,
                Trip.id == TripCountryVisit.trip_id,
            )
            .join(
                CountryVisit,
                CountryVisit.id == TripCountryVisit.country_visit_id,
            )
            .where(
                Trip.user_id == user_id,
                CountryVisit.user_id == user_id,
            )
        ).all()
    )

    # ---------------------------------------------------------
    # 3. Countries from associated city visits
    # ---------------------------------------------------------

    city_country_codes = set(
        session.scalars(
            select(City.country_code)
            .select_from(TripCityVisit)
            .join(
                Trip,
                Trip.id == TripCityVisit.trip_id,
            )
            .join(
                CityVisit,
                CityVisit.id == TripCityVisit.city_visit_id,
            )
            .join(
                City,
                City.id == CityVisit.city_id,
            )
            .where(
                Trip.user_id == user_id,
                CityVisit.user_id == user_id,
            )
        ).all()
    )

    country_codes.update(city_country_codes)

    countries_across_trips = len(country_codes)

    # ---------------------------------------------------------
    # 4. Trips with explicitly associated flights
    # ---------------------------------------------------------

    trip_ids_with_flights = set(
        session.scalars(
            select(TripFlight.trip_id)
            .select_from(TripFlight)
            .join(
                Trip,
                Trip.id == TripFlight.trip_id,
            )
            .join(
                Flight,
                Flight.id == TripFlight.flight_id,
            )
            .where(
                Trip.user_id == user_id,
                Flight.user_id == user_id,
            )
        ).all()
    )

    # ---------------------------------------------------------
    # 5. Response
    # ---------------------------------------------------------

    return TripStatisticsOverviewResponse(
        total_trips=total_trips,
        dated_trips=dated_trips,
        countries_across_trips=countries_across_trips,
        trips_with_flights=len(trip_ids_with_flights),
    )
