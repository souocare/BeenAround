"""Geographic rankings derived from explicit personal visits."""

from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit

from app.schemas.statistics_geography_rankings import (
    CityVisitRanking,
    CountryVisitRanking,
    GeographyRankingsResponse,
)


RANKING_LIMIT = 5


def _get_top_countries(
    *,
    session: Session,
    user_id: UUID,
) -> list[CountryVisitRanking]:
    """Rank countries by explicit visit count."""

    visit_count = func.count(CountryVisit.id).label("visit_count")

    rows = session.execute(
        select(
            Country.code,
            Country.name,
            visit_count,
        )
        .select_from(CountryVisit)
        .join(
            Country,
            Country.code == CountryVisit.country_code,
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
        .limit(RANKING_LIMIT)
    ).all()

    return [
        CountryVisitRanking(
            country_code=row.code,
            country_name=row.name,
            visit_count=row.visit_count,
        )
        for row in rows
    ]


def _get_top_cities(
    *,
    session: Session,
    user_id: UUID,
) -> list[CityVisitRanking]:
    """Rank cities by explicit visit count."""

    visit_count = func.count(CityVisit.id).label("visit_count")

    rows = session.execute(
        select(
            City.id.label("city_id"),
            City.name.label("city_name"),
            Country.code.label("country_code"),
            Country.name.label("country_name"),
            visit_count,
        )
        .select_from(CityVisit)
        .join(
            City,
            City.id == CityVisit.city_id,
        )
        .join(
            Country,
            Country.code == City.country_code,
        )
        .where(
            CityVisit.user_id == user_id,
        )
        .group_by(
            City.id,
            City.name,
            Country.code,
            Country.name,
        )
        .order_by(
            visit_count.desc(),
            City.id.asc(),
        )
        .limit(RANKING_LIMIT)
    ).all()

    return [
        CityVisitRanking(
            city_id=row.city_id,
            city_name=row.city_name,
            country_code=row.country_code,
            country_name=row.country_name,
            visit_count=row.visit_count,
        )
        for row in rows
    ]


def get_geography_rankings(
    *,
    session: Session,
    user_id: UUID,
) -> GeographyRankingsResponse:
    """Return the user's top visited countries and cities."""

    return GeographyRankingsResponse(
        countries=_get_top_countries(
            session=session,
            user_id=user_id,
        ),
        cities=_get_top_cities(
            session=session,
            user_id=user_id,
        ),
    )
