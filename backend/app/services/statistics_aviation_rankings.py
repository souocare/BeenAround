"""Read-only rankings of completed personal flights."""

from collections import Counter
from uuid import UUID

from sqlalchemy import func, select, union_all
from sqlalchemy.orm import Session

from app.models.airline import Airline
from app.models.airport import Airport
from app.models.flight import Flight

from app.schemas.statistics_aviation_rankings import (
    AviationAirlineRanking,
    AviationAirportDestination,
    AviationAirportRanking,
    AviationRankingsResponse,
    AviationRouteRanking,
)

from app.services.statistics_aviation_queries import (
    airline_display_name,
    normalized_airline_name,
)


RANKING_LIMIT = 5


def _airport_code(airport: Airport) -> str:
    """Return the best available public airport identifier."""

    return airport.iata_code or airport.icao_code or airport.ident


def _airport_destination(
    airport: Airport,
) -> AviationAirportDestination:
    """Build an airport representation from the shared catalog."""

    return AviationAirportDestination(
        airport_id=airport.id,
        airport_name=airport.name,
        airport_code=_airport_code(airport),
        country_code=airport.country_code,
    )


def _get_airport_rankings(
    *,
    session: Session,
    user_id: UUID,
) -> list[AviationAirportRanking]:
    """Rank airports by completed-flight departure and arrival movements."""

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

    rows = session.execute(
        select(
            Airport,
            movement_count,
        )
        .join(
            movements,
            movements.c.airport_id == Airport.id,
        )
        .group_by(Airport.id)
        .order_by(
            movement_count.desc(),
            Airport.id.asc(),
        )
        .limit(RANKING_LIMIT)
    ).all()

    return [
        AviationAirportRanking(
            airport_id=airport.id,
            airport_name=airport.name,
            airport_code=_airport_code(airport),
            country_code=airport.country_code,
            movement_count=count,
        )
        for airport, count in rows
    ]


def _get_airline_rankings(
    *,
    session: Session,
    user_id: UUID,
) -> list[AviationAirlineRanking]:
    """Rank identified airlines by completed-flight count."""

    display_name = airline_display_name()
    normalized_name = normalized_airline_name()

    flight_count = func.count(Flight.id).label("flight_count")

    rows = session.execute(
        select(
            func.min(display_name).label("airline_name"),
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
            display_name.is_not(None),
            display_name != "",
        )
        .group_by(normalized_name)
        .order_by(
            flight_count.desc(),
            normalized_name.asc(),
        )
        .limit(RANKING_LIMIT)
    ).all()

    return [
        AviationAirlineRanking(
            airline_name=row.airline_name,
            flight_count=row.flight_count,
        )
        for row in rows
    ]


def _get_route_rankings(
    *,
    session: Session,
    user_id: UUID,
) -> list[AviationRouteRanking]:
    """Rank undirected airport connections in completed flights."""

    rows = session.execute(
        select(
            Flight.departure_airport_id,
            Flight.arrival_airport_id,
        ).where(
            Flight.user_id == user_id,
            Flight.status == "flown",
        )
    ).all()

    route_counts: Counter[tuple[int, int]] = Counter()

    for departure_id, arrival_id in rows:
        route_key = (
            min(departure_id, arrival_id),
            max(departure_id, arrival_id),
        )

        route_counts[route_key] += 1

    if not route_counts:
        return []

    top_routes = sorted(
        route_counts.items(),
        key=lambda item: (
            -item[1],
            item[0][0],
            item[0][1],
        ),
    )[:RANKING_LIMIT]

    airport_ids = {airport_id for route, _ in top_routes for airport_id in route}

    airports = session.scalars(
        select(Airport).where(
            Airport.id.in_(airport_ids),
        )
    ).all()

    airports_by_id = {airport.id: airport for airport in airports}

    rankings = []

    for (first_id, second_id), count in top_routes:
        first_airport = airports_by_id[first_id]
        second_airport = airports_by_id[second_id]

        rankings.append(
            AviationRouteRanking(
                first_airport=_airport_destination(
                    first_airport,
                ),
                second_airport=_airport_destination(
                    second_airport,
                ),
                flight_count=count,
            )
        )

    return rankings


def get_aviation_rankings(
    *,
    session: Session,
    user_id: UUID,
) -> AviationRankingsResponse:
    """Return the most frequently used aviation entities for one user.

    Only completed flights contribute.

    Rankings are independent from optional Trip associations.
    """

    return AviationRankingsResponse(
        airports=_get_airport_rankings(
            session=session,
            user_id=user_id,
        ),
        airlines=_get_airline_rankings(
            session=session,
            user_id=user_id,
        ),
        routes=_get_route_rankings(
            session=session,
            user_id=user_id,
        ),
    )
