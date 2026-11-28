"""Aggregate persistence queries for instance administration."""

from dataclasses import dataclass

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.city_visit import CityVisit
from app.models.country_visit import CountryVisit
from app.models.flight import Flight
from app.models.trip import Trip
from app.models.user import User


@dataclass(frozen=True, slots=True)
class UserAggregates:
    """Instance-wide account counts."""

    registered_count: int
    active_count: int
    inactive_count: int
    admin_count: int
    active_admin_count: int


@dataclass(frozen=True, slots=True)
class TravelRecordAggregates:
    """Instance-wide counts of independently stored travel records."""

    country_visits_count: int
    city_visits_count: int
    flights_count: int
    trips_count: int


def get_user_aggregates(
    session: Session,
) -> UserAggregates:
    """Return aggregate account counts without loading individual users."""

    statement = select(
        func.count(User.id),
        func.count(User.id).filter(
            User.is_active.is_(True),
        ),
        func.count(User.id).filter(
            User.is_active.is_(False),
        ),
        func.count(User.id).filter(
            User.is_admin.is_(True),
        ),
        func.count(User.id).filter(
            User.is_admin.is_(True),
            User.is_active.is_(True),
        ),
    )

    (
        registered_count,
        active_count,
        inactive_count,
        admin_count,
        active_admin_count,
    ) = session.execute(statement).one()

    return UserAggregates(
        registered_count=registered_count,
        active_count=active_count,
        inactive_count=inactive_count,
        admin_count=admin_count,
        active_admin_count=active_admin_count,
    )


def get_travel_record_aggregates(
    session: Session,
) -> TravelRecordAggregates:
    """Count all stored travel records independently of their associations."""

    statement = select(
        select(func.count()).select_from(CountryVisit).scalar_subquery(),
        select(func.count()).select_from(CityVisit).scalar_subquery(),
        select(func.count()).select_from(Flight).scalar_subquery(),
        select(func.count()).select_from(Trip).scalar_subquery(),
    )

    (
        country_visits_count,
        city_visits_count,
        flights_count,
        trips_count,
    ) = session.execute(statement).one()

    return TravelRecordAggregates(
        country_visits_count=country_visits_count,
        city_visits_count=city_visits_count,
        flights_count=flights_count,
        trips_count=trips_count,
    )
