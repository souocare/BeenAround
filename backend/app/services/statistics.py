"""Read-only aggregation services for personal travel statistics."""

from collections import defaultdict
from uuid import UUID

from sqlalchemy import func, select, union
from sqlalchemy.orm import Session

from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.residence import Residence
from app.schemas.statistics import (
    ContinentCoverage,
    GeographicCoverageCount,
    GeographicCoverageResponse,
)
from sqlalchemy.orm import aliased

from app.domain.geographic_distance import (
    great_circle_distance_km,
)

from app.models.airport import Airport
from app.models.city_visit import CityVisit
from app.models.flight import Flight
from app.models.trip import Trip

from app.schemas.statistics import (
    StatisticsOverviewResponse,
    StatisticsOverviewSummary,
)
from app.schemas.statistics import (
    StatisticsTimelineResponse,
    StatisticsTimelineYear,
)


def _coverage(
    *,
    explored: int,
    total: int,
) -> GeographicCoverageCount:
    """Calculate a percentage without assuming catalog size."""

    percentage = round(explored / total * 100, 2) if total > 0 else 0.0

    return GeographicCoverageCount(
        explored=explored,
        total=total,
        percentage=percentage,
    )


def get_geographic_coverage(
    *,
    session: Session,
    user_id: UUID,
) -> GeographicCoverageResponse:
    """Calculate geographic coverage for one authenticated user.

    A country is explored when the user has at least one
    CountryVisit or Residence referencing that country.

    Each country contributes at most once, regardless of
    the number of visits or residences.

    Wishlist entries do not contribute to exploration.
    """

    # ---------------------------------------------------------
    # 1. Geographic catalog denominators
    # ---------------------------------------------------------

    catalog_rows = session.execute(
        select(
            Country.continent,
            func.count(Country.code),
        )
        .group_by(Country.continent)
        .order_by(Country.continent)
    ).all()

    totals_by_continent = {continent: total for continent, total in catalog_rows}

    # ---------------------------------------------------------
    # 2. Unique explored countries
    # ---------------------------------------------------------

    explored_country_codes = union(
        select(CountryVisit.country_code.label("country_code")).where(
            CountryVisit.user_id == user_id
        ),
        select(Residence.country_code.label("country_code")).where(Residence.user_id == user_id),
    ).subquery()

    # UNION removes duplicates across both record types.
    #
    # Join against the catalog to obtain authoritative
    # continent information.
    explored_rows = session.execute(
        select(
            Country.continent,
            func.count(Country.code),
        )
        .join(
            explored_country_codes,
            Country.code == explored_country_codes.c.country_code,
        )
        .group_by(Country.continent)
    ).all()

    explored_by_continent = defaultdict(int)

    for continent, explored in explored_rows:
        explored_by_continent[continent] = explored

    # ---------------------------------------------------------
    # 3. World totals
    # ---------------------------------------------------------

    world_total = sum(totals_by_continent.values())

    world_explored = sum(explored_by_continent.values())

    # ---------------------------------------------------------
    # 4. Continent coverage
    # ---------------------------------------------------------

    continents = []

    for continent, total in totals_by_continent.items():
        coverage = _coverage(
            explored=explored_by_continent[continent],
            total=total,
        )

        continents.append(
            ContinentCoverage(
                name=continent,
                explored=coverage.explored,
                total=coverage.total,
                percentage=coverage.percentage,
            )
        )

    # ---------------------------------------------------------
    # 5. Response
    # ---------------------------------------------------------

    return GeographicCoverageResponse(
        world=_coverage(
            explored=world_explored,
            total=world_total,
        ),
        continents=continents,
    )


def get_statistics_overview(
    *,
    session: Session,
    user_id: UUID,
) -> StatisticsOverviewResponse:
    """Calculate the main statistics for one user.

    Travel records are counted independently from their
    optional Trip associations.

    Geographic exploration includes visits and residences.
    Aviation statistics include completed flights only.
    """

    # ---------------------------------------------------------
    # 1. Geographic exploration
    # ---------------------------------------------------------

    exploration = get_geographic_coverage(
        session=session,
        user_id=user_id,
    )

    countries = exploration.world.explored

    continents = sum(1 for continent in exploration.continents if continent.explored > 0)

    # ---------------------------------------------------------
    # 2. Unique explored cities
    # ---------------------------------------------------------

    explored_city_ids = union(
        select(CityVisit.city_id.label("city_id")).where(CityVisit.user_id == user_id),
        select(Residence.city_id.label("city_id")).where(
            Residence.user_id == user_id,
            Residence.city_id.is_not(None),
        ),
    ).subquery()

    cities = session.scalar(select(func.count()).select_from(explored_city_ids)) or 0

    # ---------------------------------------------------------
    # 3. Trips
    # ---------------------------------------------------------

    trips = session.scalar(select(func.count(Trip.id)).where(Trip.user_id == user_id)) or 0

    # ---------------------------------------------------------
    # 4. Completed flights and geographic distance
    # ---------------------------------------------------------

    departure_airport = aliased(Airport)
    arrival_airport = aliased(Airport)

    flight_rows = session.execute(
        select(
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

    flights = len(flight_rows)

    distance_km = 0.0
    flights_with_distance = 0

    for (
        departure_latitude,
        departure_longitude,
        arrival_latitude,
        arrival_longitude,
    ) in flight_rows:
        coordinates = (
            departure_latitude,
            departure_longitude,
            arrival_latitude,
            arrival_longitude,
        )

        if any(value is None for value in coordinates):
            continue

        distance_km += great_circle_distance_km(
            start_latitude=departure_latitude,
            start_longitude=departure_longitude,
            end_latitude=arrival_latitude,
            end_longitude=arrival_longitude,
        )

        flights_with_distance += 1

    # ---------------------------------------------------------
    # 5. Response
    # ---------------------------------------------------------

    return StatisticsOverviewResponse(
        exploration=exploration,
        summary=StatisticsOverviewSummary(
            countries=countries,
            cities=cities,
            continents=continents,
            flights=flights,
            trips=trips,
            distance_km=round(distance_km, 1),
            flights_with_distance=flights_with_distance,
        ),
    )


def get_statistics_timeline(
    *,
    session: Session,
    user_id: UUID,
) -> StatisticsTimelineResponse:
    """Calculate annual travel activity for one user.

    New countries and cities represent their first recorded visit
    year, using explicit country and city visits only.

    Residences and wishlist destinations do not contribute to
    the annual travel activity metrics.

    Completed flights are assigned to their departure year.

    Trips are assigned to their recorded start year, without
    assuming that they have been completed.

    Unknown Trip start dates are excluded from annual metrics.
    """

    # ---------------------------------------------------------
    # 1. First recorded visit year per country
    # ---------------------------------------------------------

    country_visit_rows = session.execute(
        select(
            CountryVisit.country_code,
            CountryVisit.started_on,
        ).where(
            CountryVisit.user_id == user_id,
            CountryVisit.started_on.is_not(None),
        )
    ).all()

    first_year_by_country: dict[str, int] = {}

    for country_code, started_on in country_visit_rows:
        year = started_on.year

        previous_year = first_year_by_country.get(country_code)

        if previous_year is None or year < previous_year:
            first_year_by_country[country_code] = year

    # ---------------------------------------------------------
    # 2. Annual new countries
    # ---------------------------------------------------------

    new_countries_by_year: dict[int, int] = {}

    for year in first_year_by_country.values():
        new_countries_by_year[year] = new_countries_by_year.get(year, 0) + 1

    # ---------------------------------------------------------
    # 3. First recorded visit year per city
    # ---------------------------------------------------------

    city_visit_rows = session.execute(
        select(
            CityVisit.city_id,
            CityVisit.started_on,
        ).where(
            CityVisit.user_id == user_id,
        )
    ).all()

    first_year_by_city: dict[int, int] = {}

    for city_id, started_on in city_visit_rows:
        year = started_on.year

        previous_year = first_year_by_city.get(city_id)

        if previous_year is None or year < previous_year:
            first_year_by_city[city_id] = year

    # ---------------------------------------------------------
    # 4. Annual new cities
    # ---------------------------------------------------------

    new_cities_by_year: dict[int, int] = {}

    for year in first_year_by_city.values():
        new_cities_by_year[year] = new_cities_by_year.get(year, 0) + 1

    # ---------------------------------------------------------
    # 4. Annual new cities
    # ---------------------------------------------------------

    new_cities_by_year: dict[int, int] = {}

    for year in first_year_by_city.values():
        new_cities_by_year[year] = new_cities_by_year.get(year, 0) + 1

    # ---------------------------------------------------------
    # 3. Completed flights by departure year
    # ---------------------------------------------------------

    flight_dates = session.scalars(
        select(Flight.departure_on).where(
            Flight.user_id == user_id,
            Flight.status == "flown",
        )
    ).all()

    flights_by_year: dict[int, int] = {}

    for departure_on in flight_dates:
        year = departure_on.year

        flights_by_year[year] = flights_by_year.get(year, 0) + 1

    # ---------------------------------------------------------
    # 4. Trips by recorded start year
    # ---------------------------------------------------------

    trip_dates = session.scalars(
        select(Trip.started_on).where(
            Trip.user_id == user_id,
            Trip.started_on.is_not(None),
        )
    ).all()

    trips_by_year: dict[int, int] = {}

    for started_on in trip_dates:
        year = started_on.year

        trips_by_year[year] = trips_by_year.get(year, 0) + 1

    # ---------------------------------------------------------
    # 5. Combine available years
    # ---------------------------------------------------------

    years = sorted(
        set(new_countries_by_year)
        | set(new_cities_by_year)
        | set(flights_by_year)
        | set(trips_by_year)
    )

    return StatisticsTimelineResponse(
        years=[
            StatisticsTimelineYear(
                year=year,
                new_countries=new_countries_by_year.get(year, 0),
                new_cities=new_cities_by_year.get(year, 0),
                flights=flights_by_year.get(year, 0),
                trips=trips_by_year.get(year, 0),
            )
            for year in years
        ]
    )
