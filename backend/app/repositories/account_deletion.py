"""Database integrity checks for permanent account deletion."""

from uuid import UUID

from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app.models.city_visit import CityVisit
from app.models.country_visit import CountryVisit
from app.models.flight import Flight
from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight


class AccountDeletionIntegrityError(Exception):
    """Account deletion would affect inconsistent personal relationships."""


def ensure_account_deletion_integrity(
    *,
    session: Session,
    user_id: UUID,
) -> None:
    """Reject deletion when affected relationships cross user boundaries.

    The caller must hold the database write reservation.

    Only relationships involving the account being deleted are checked.
    Unrelated inconsistencies do not prevent an otherwise valid deletion.

    No records are modified or loaded into memory.
    """

    city_country_relationship = (
        select(CityVisit.id)
        .select_from(CityVisit)
        .join(
            CountryVisit,
            CountryVisit.id == CityVisit.country_visit_id,
        )
        .where(
            CityVisit.user_id != CountryVisit.user_id,
            or_(
                CityVisit.user_id == user_id,
                CountryVisit.user_id == user_id,
            ),
        )
    )

    trip_country_relationship = (
        select(TripCountryVisit.trip_id)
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
            Trip.user_id != CountryVisit.user_id,
            or_(
                Trip.user_id == user_id,
                CountryVisit.user_id == user_id,
            ),
        )
    )

    trip_city_relationship = (
        select(TripCityVisit.trip_id)
        .select_from(TripCityVisit)
        .join(
            Trip,
            Trip.id == TripCityVisit.trip_id,
        )
        .join(
            CityVisit,
            CityVisit.id == TripCityVisit.city_visit_id,
        )
        .where(
            Trip.user_id != CityVisit.user_id,
            or_(
                Trip.user_id == user_id,
                CityVisit.user_id == user_id,
            ),
        )
    )

    trip_flight_relationship = (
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
            Trip.user_id != Flight.user_id,
            or_(
                Trip.user_id == user_id,
                Flight.user_id == user_id,
            ),
        )
    )

    has_inconsistent_relationships = session.scalar(
        select(
            or_(
                city_country_relationship.exists(),
                trip_country_relationship.exists(),
                trip_city_relationship.exists(),
                trip_flight_relationship.exists(),
            )
        )
    )

    if has_inconsistent_relationships:
        raise AccountDeletionIntegrityError(
            "Account deletion would affect inconsistent personal relationships."
        )