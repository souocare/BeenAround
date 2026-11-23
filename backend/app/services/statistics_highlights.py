"""Aggregated highlights from personal travel history."""

from uuid import UUID

from sqlalchemy import distinct, func, select
from sqlalchemy.orm import Session

from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.residence import Residence

from app.schemas.statistics_highlights import (
    GeographyHighlights,
    MostVisitedCity,
    MostVisitedCountry,
    StatisticsHighlightsResponse,
)
from sqlalchemy import union_all
from sqlalchemy.orm import aliased

from app.domain.geographic_distance import great_circle_distance_km
from app.models.airline import Airline
from app.models.airport import Airport
from app.models.flight import Flight

from app.schemas.statistics_highlights import (
    AviationHighlights,
    LongestFlight,
    MostFlownAirline,
    MostUsedAirport,
)
from collections import defaultdict

from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight

from app.schemas.statistics_highlights import (
    LongestTrip,
    MostDestinationsTrip,
    MostFlightsTrip,
    TripsHighlights,
)
from app.services.statistics_aviation_queries import (
    airline_display_name,
    normalized_airline_name,
)


def _get_most_visited_country(
    *,
    session: Session,
    user_id: UUID,
) -> MostVisitedCountry | None:
    """Find the country with the most explicit country visits."""

    visit_count = func.count(CountryVisit.id)

    statement = (
        select(
            Country.code,
            Country.name,
            visit_count.label("visit_count"),
        )
        .join(
            CountryVisit,
            CountryVisit.country_code == Country.code,
        )
        .where(
            CountryVisit.user_id == user_id,
        )
        .group_by(
            Country.code,
            Country.name,
        )
        .order_by(
            visit_count.desc(),
            Country.code.asc(),
        )
        .limit(1)
    )

    row = session.execute(statement).one_or_none()

    if row is None:
        return None

    return MostVisitedCountry(
        country_code=row.code,
        country_name=row.name,
        visit_count=row.visit_count,
    )


def _get_most_visited_city(
    *,
    session: Session,
    user_id: UUID,
) -> MostVisitedCity | None:
    """Find the city with the most explicit city visits."""

    visit_count = func.count(CityVisit.id)

    statement = (
        select(
            City.id,
            City.name,
            City.country_code,
            visit_count.label("visit_count"),
        )
        .join(
            CityVisit,
            CityVisit.city_id == City.id,
        )
        .where(
            CityVisit.user_id == user_id,
        )
        .group_by(
            City.id,
            City.name,
            City.country_code,
        )
        .order_by(
            visit_count.desc(),
            City.id.asc(),
        )
        .limit(1)
    )

    row = session.execute(statement).one_or_none()

    if row is None:
        return None

    return MostVisitedCity(
        city_id=row.id,
        city_name=row.name,
        country_code=row.country_code,
        visit_count=row.visit_count,
    )


def _count_countries_lived_in(
    *,
    session: Session,
    user_id: UUID,
) -> int:
    """Count distinct countries with recorded residences."""

    statement = select(func.count(distinct(Residence.country_code))).where(
        Residence.user_id == user_id,
    )

    return session.scalar(statement) or 0


def get_geography_highlights(
    *,
    session: Session,
    user_id: UUID,
) -> GeographyHighlights:
    """Calculate geographic highlights for one user."""

    return GeographyHighlights(
        most_visited_country=_get_most_visited_country(
            session=session,
            user_id=user_id,
        ),
        most_visited_city=_get_most_visited_city(
            session=session,
            user_id=user_id,
        ),
        countries_lived_in=_count_countries_lived_in(
            session=session,
            user_id=user_id,
        ),
    )


def _get_most_used_airport(
    *,
    session: Session,
    user_id: UUID,
) -> MostUsedAirport | None:
    """Find the airport with most completed-flight movements."""

    movements = union_all(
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

    movement_count = func.count().label("movement_count")

    statement = (
        select(
            Airport.id,
            Airport.name,
            Airport.country_code,
            Airport.iata_code,
            Airport.icao_code,
            movement_count,
        )
        .join(
            movements,
            movements.c.airport_id == Airport.id,
        )
        .group_by(
            Airport.id,
            Airport.name,
            Airport.country_code,
            Airport.iata_code,
            Airport.icao_code,
        )
        .order_by(
            movement_count.desc(),
            Airport.id.asc(),
        )
        .limit(1)
    )

    row = session.execute(statement).one_or_none()

    if row is None:
        return None

    return MostUsedAirport(
        airport_id=row.id,
        airport_name=row.name,
        country_code=row.country_code,
        iata_code=row.iata_code,
        icao_code=row.icao_code,
        movement_count=row.movement_count,
    )


def _get_most_flown_airline(
    *,
    session: Session,
    user_id: UUID,
) -> MostFlownAirline | None:
    """Find the most frequently recorded airline in completed flights.

    Catalog airlines and manually entered airline names participate
    in the same ranking.

    Names are grouped case-insensitively after trimming whitespace.
    """

    airline_name = airline_display_name()
    normalized_name = normalized_airline_name()

    flight_count = func.count(Flight.id).label("flight_count")

    statement = (
        select(
            func.min(airline_name).label("airline_name"),
            flight_count,
        )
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
        .group_by(normalized_name)
        .order_by(
            flight_count.desc(),
            normalized_name.asc(),
        )
        .limit(1)
    )

    row = session.execute(statement).one_or_none()

    if row is None:
        return None

    return MostFlownAirline(
        airline_name=row.airline_name,
        flight_count=row.flight_count,
    )


def _get_longest_flight(
    *,
    session: Session,
    user_id: UUID,
) -> LongestFlight | None:
    """Find the longest completed flight by great-circle distance."""

    departure_airport = aliased(Airport)
    arrival_airport = aliased(Airport)

    statement = (
        select(
            Flight.id.label("flight_id"),
            departure_airport.iata_code.label("departure_iata"),
            departure_airport.icao_code.label("departure_icao"),
            departure_airport.ident.label("departure_ident"),
            departure_airport.latitude.label("departure_latitude"),
            departure_airport.longitude.label("departure_longitude"),
            arrival_airport.iata_code.label("arrival_iata"),
            arrival_airport.icao_code.label("arrival_icao"),
            arrival_airport.ident.label("arrival_ident"),
            arrival_airport.latitude.label("arrival_latitude"),
            arrival_airport.longitude.label("arrival_longitude"),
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

    longest: LongestFlight | None = None
    longest_distance = -1.0

    for row in rows:
        distance = great_circle_distance_km(
            start_latitude=row.departure_latitude,
            start_longitude=row.departure_longitude,
            end_latitude=row.arrival_latitude,
            end_longitude=row.arrival_longitude,
        )

        # Deterministic tie-breaking by flight UUID.
        if longest is not None:
            if distance < longest_distance:
                continue

            if distance == longest_distance and str(row.flight_id) >= str(longest.flight_id):
                continue

        longest_distance = distance

        departure_code = row.departure_iata or row.departure_icao or row.departure_ident

        arrival_code = row.arrival_iata or row.arrival_icao or row.arrival_ident

        longest = LongestFlight(
            flight_id=row.flight_id,
            departure_airport_code=departure_code,
            arrival_airport_code=arrival_code,
            distance_km=round(distance, 1),
        )

    return longest


def get_aviation_highlights(
    *,
    session: Session,
    user_id: UUID,
) -> AviationHighlights:
    """Calculate aviation highlights for one user."""

    return AviationHighlights(
        most_used_airport=_get_most_used_airport(
            session=session,
            user_id=user_id,
        ),
        most_flown_airline=_get_most_flown_airline(
            session=session,
            user_id=user_id,
        ),
        longest_flight=_get_longest_flight(
            session=session,
            user_id=user_id,
        ),
    )


def get_statistics_highlights(
    *,
    session: Session,
    user_id: UUID,
) -> StatisticsHighlightsResponse:
    """Collect personal highlights grouped by statistics domain."""

    return StatisticsHighlightsResponse(
        geography=get_geography_highlights(
            session=session,
            user_id=user_id,
        ),
        aviation=get_aviation_highlights(
            session=session,
            user_id=user_id,
        ),
    )


def _get_most_destinations_trip(
    *,
    session: Session,
    user_id: UUID,
) -> MostDestinationsTrip | None:
    """Find the Trip with the most distinct associated destinations.

    Distinct cities count individually. A country counts only when
    no associated city already represents that country.
    """

    # ---------------------------------------------------------
    # 1. Country visits explicitly associated with owned Trips
    # ---------------------------------------------------------

    country_rows = session.execute(
        select(
            TripCountryVisit.trip_id,
            CountryVisit.country_code,
        )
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

    countries_by_trip: dict[UUID, set[str]] = defaultdict(set)

    for trip_id, country_code in country_rows:
        countries_by_trip[trip_id].add(country_code)

    # ---------------------------------------------------------
    # 2. City visits explicitly associated with owned Trips
    # ---------------------------------------------------------

    city_rows = session.execute(
        select(
            TripCityVisit.trip_id,
            CityVisit.city_id,
            City.country_code,
        )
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

    cities_by_trip: dict[UUID, set[int]] = defaultdict(set)
    city_countries_by_trip: dict[UUID, set[str]] = defaultdict(set)

    for trip_id, city_id, country_code in city_rows:
        cities_by_trip[trip_id].add(city_id)
        city_countries_by_trip[trip_id].add(country_code)

    # ---------------------------------------------------------
    # 3. Count distinct destinations for each Trip
    # ---------------------------------------------------------

    trip_ids = set(countries_by_trip) | set(cities_by_trip)

    if not trip_ids:
        return None

    destinations_by_trip: dict[UUID, int] = {}

    for trip_id in trip_ids:
        distinct_cities = cities_by_trip[trip_id]

        countries_without_cities = countries_by_trip[trip_id] - city_countries_by_trip[trip_id]

        destinations_by_trip[trip_id] = len(distinct_cities) + len(countries_without_cities)

    # ---------------------------------------------------------
    # 4. Select winner
    # ---------------------------------------------------------

    winning_trip_id = min(
        destinations_by_trip,
        key=lambda trip_id: (
            -destinations_by_trip[trip_id],
            str(trip_id),
        ),
    )

    trip = session.get(Trip, winning_trip_id)

    if trip is None:
        return None

    return MostDestinationsTrip(
        trip_id=trip.id,
        trip_name=trip.name,
        destination_count=destinations_by_trip[winning_trip_id],
    )


def _get_most_flights_trip(
    *,
    session: Session,
    user_id: UUID,
) -> MostFlightsTrip | None:
    """Find the Trip with the most explicitly associated flights."""

    flight_count = func.count(TripFlight.flight_id)

    statement = (
        select(
            Trip.id,
            Trip.name,
            flight_count.label("flight_count"),
        )
        .join(
            TripFlight,
            TripFlight.trip_id == Trip.id,
        )
        .join(
            Flight,
            Flight.id == TripFlight.flight_id,
        )
        .where(
            Trip.user_id == user_id,
            Flight.user_id == user_id,
        )
        .group_by(
            Trip.id,
            Trip.name,
        )
        .order_by(
            flight_count.desc(),
            Trip.id.asc(),
        )
        .limit(1)
    )

    row = session.execute(statement).one_or_none()

    if row is None:
        return None

    return MostFlightsTrip(
        trip_id=row.id,
        trip_name=row.name,
        flight_count=row.flight_count,
    )


def _get_longest_trip(
    *,
    session: Session,
    user_id: UUID,
) -> LongestTrip | None:
    """Find the longest Trip with exact start and end dates."""

    trips = session.scalars(
        select(Trip).where(
            Trip.user_id == user_id,
            Trip.started_on.is_not(None),
            Trip.ended_on.is_not(None),
            Trip.started_on_precision == "day",
            Trip.ended_on_precision == "day",
        )
    ).all()

    longest: LongestTrip | None = None

    for trip in trips:
        duration_days = (trip.ended_on - trip.started_on).days + 1

        if duration_days < 1:
            continue

        if longest is not None:
            if duration_days < longest.duration_days:
                continue

            if duration_days == longest.duration_days and str(trip.id) >= str(longest.trip_id):
                continue

        longest = LongestTrip(
            trip_id=trip.id,
            trip_name=trip.name,
            duration_days=duration_days,
        )

    return longest


def get_trips_highlights(
    *,
    session: Session,
    user_id: UUID,
) -> TripsHighlights:
    """Calculate Trip highlights for one authenticated user."""

    return TripsHighlights(
        most_destinations_trip=_get_most_destinations_trip(
            session=session,
            user_id=user_id,
        ),
        most_flights_trip=_get_most_flights_trip(
            session=session,
            user_id=user_id,
        ),
        longest_trip=_get_longest_trip(
            session=session,
            user_id=user_id,
        ),
    )


def get_statistics_highlights(
    *,
    session: Session,
    user_id: UUID,
) -> StatisticsHighlightsResponse:
    """Collect personal highlights grouped by statistics domain."""

    return StatisticsHighlightsResponse(
        geography=get_geography_highlights(
            session=session,
            user_id=user_id,
        ),
        aviation=get_aviation_highlights(
            session=session,
            user_id=user_id,
        ),
        trips=get_trips_highlights(
            session=session,
            user_id=user_id,
        ),
    )
