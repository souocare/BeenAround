"""Read-only aggregation of residences and global wishlist destinations."""

from collections import defaultdict
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.city import City
from app.models.country import Country
from app.models.residence import Residence
from app.models.wishlist_entry import WishlistEntry
from app.schemas.statistics_geography_personal_details import (
    GeographyPersonalDetailsResponse,
    ResidenceCitySummary,
    ResidenceCountrySummary,
    ResidenceStatistics,
    WishlistCitySummary,
    WishlistCountrySummary,
    WishlistStatistics,
)


def _get_residence_statistics(
    *,
    session: Session,
    user_id: UUID,
) -> ResidenceStatistics:
    """Summarize explicit residences belonging to one user."""

    residence_count = (
        session.scalar(
            select(func.count(Residence.id)).where(
                Residence.user_id == user_id,
            )
        )
        or 0
    )

    rows = session.execute(
        select(
            Residence.country_code,
            Country.name.label("country_name"),
            Residence.city_id,
            City.name.label("city_name"),
        )
        .select_from(Residence)
        .join(
            Country,
            Country.code == Residence.country_code,
        )
        .outerjoin(
            City,
            City.id == Residence.city_id,
        )
        .where(
            Residence.user_id == user_id,
        )
        .distinct()
    ).all()

    country_names: dict[str, str] = {}
    cities_by_country: dict[str, dict[int, str]] = defaultdict(dict)

    for country_code, country_name, city_id, city_name in rows:
        country_names[country_code] = country_name

        if city_id is not None and city_name is not None:
            cities_by_country[country_code][city_id] = city_name

    countries = [
        ResidenceCountrySummary(
            country_code=country_code,
            country_name=country_name,
            cities=[
                ResidenceCitySummary(
                    city_id=city_id,
                    city_name=city_name,
                )
                for city_id, city_name in sorted(
                    cities_by_country[country_code].items(),
                    key=lambda item: (item[1].casefold(), item[0]),
                )
            ],
        )
        for country_code, country_name in sorted(
            country_names.items(),
            key=lambda item: (item[1].casefold(), item[0]),
        )
    ]

    city_count = sum(len(country.cities) for country in countries)

    return ResidenceStatistics(
        country_count=len(countries),
        city_count=city_count,
        residence_count=residence_count,
        countries=countries,
    )


def _get_wishlist_statistics(
    *,
    session: Session,
    user_id: UUID,
) -> WishlistStatistics:
    """Summarize explicit global wishlist destinations."""

    # Country entries: only explicitly saved countries.
    country_rows = session.execute(
        select(
            Country.code,
            Country.name,
        )
        .select_from(WishlistEntry)
        .join(
            Country,
            Country.code == WishlistEntry.country_code,
        )
        .where(
            WishlistEntry.user_id == user_id,
            WishlistEntry.country_code.is_not(None),
        )
        .order_by(
            Country.name,
            Country.code,
        )
    ).all()

    countries = [
        WishlistCountrySummary(
            country_code=country_code,
            country_name=country_name,
        )
        for country_code, country_name in country_rows
    ]

    # City entries: city country is obtained from the shared catalog.
    # A city does not imply a country wishlist entry.
    city_rows = session.execute(
        select(
            City.id,
            City.name,
            City.country_code,
            Country.name.label("country_name"),
        )
        .select_from(WishlistEntry)
        .join(
            City,
            City.id == WishlistEntry.city_id,
        )
        .join(
            Country,
            Country.code == City.country_code,
        )
        .where(
            WishlistEntry.user_id == user_id,
            WishlistEntry.city_id.is_not(None),
        )
        .order_by(
            City.name,
            City.id,
        )
    ).all()

    cities = [
        WishlistCitySummary(
            city_id=city_id,
            city_name=city_name,
            country_code=country_code,
            country_name=country_name,
        )
        for city_id, city_name, country_code, country_name in city_rows
    ]

    return WishlistStatistics(
        country_count=len(countries),
        city_count=len(cities),
        countries=countries,
        cities=cities,
    )


def get_geography_personal_details(
    *,
    session: Session,
    user_id: UUID,
) -> GeographyPersonalDetailsResponse:
    """Return residence and global wishlist statistics for one user.

    Residences and wishlist entries remain independent of Trips.

    Wishlist destinations never contribute to explored destinations.
    """

    return GeographyPersonalDetailsResponse(
        residences=_get_residence_statistics(
            session=session,
            user_id=user_id,
        ),
        wishlist=_get_wishlist_statistics(
            session=session,
            user_id=user_id,
        ),
    )
