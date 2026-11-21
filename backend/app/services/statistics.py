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
