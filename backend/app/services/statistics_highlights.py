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
    )
