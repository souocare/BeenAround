"""Association-based records for user-owned Trips."""

from collections import defaultdict
from dataclasses import dataclass
from datetime import date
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


@dataclass(frozen=True)
class TripAssociationRecord:
    """A Trip selected by its number of associated records."""

    trip_id: UUID
    trip_name: str
    started_on: date | None
    started_on_precision: str | None
    count: int


def _record_sort_key(
    record: TripAssociationRecord,
) -> tuple[int, int, date, str]:
    """Prefer larger counts, earlier known dates, then UUID."""

    return (
        -record.count,
        1 if record.started_on is None else 0,
        record.started_on or date.max,
        str(record.trip_id),
    )


def _select_winning_trip(
    *,
    trips: list[Trip],
    counts_by_trip: dict[UUID, int],
) -> TripAssociationRecord | None:
    """Select a deterministic winner with a positive count."""

    candidates = [
        TripAssociationRecord(
            trip_id=trip.id,
            trip_name=trip.name,
            started_on=trip.started_on,
            started_on_precision=trip.started_on_precision,
            count=counts_by_trip.get(trip.id, 0),
        )
        for trip in trips
        if counts_by_trip.get(trip.id, 0) > 0
    ]

    if not candidates:
        return None

    return min(candidates, key=_record_sort_key)


def get_most_countries_trip(
    *,
    session: Session,
    user_id: UUID,
) -> TripAssociationRecord | None:
    """Find the Trip with the most distinct associated countries."""

    trips = session.scalars(
        select(Trip).where(
            Trip.user_id == user_id,
        )
    ).all()

    if not trips:
        return None

    countries_by_trip = get_trip_country_codes_by_trip(
        session=session,
        user_id=user_id,
    )

    counts_by_trip = {
        trip_id: len(country_codes) for trip_id, country_codes in countries_by_trip.items()
    }

    return _select_winning_trip(
        trips=trips,
        counts_by_trip=counts_by_trip,
    )


def get_most_flown_flights_trip(
    *,
    session: Session,
    user_id: UUID,
) -> TripAssociationRecord | None:
    """Find the Trip with the most associated completed flights."""

    trips = session.scalars(
        select(Trip).where(
            Trip.user_id == user_id,
        )
    ).all()

    if not trips:
        return None

    flights_by_trip = get_trip_flight_ids_by_trip(
        session=session,
        user_id=user_id,
        flown_only=True,
    )

    counts_by_trip = {trip_id: len(flight_ids) for trip_id, flight_ids in flights_by_trip.items()}

    return _select_winning_trip(
        trips=trips,
        counts_by_trip=counts_by_trip,
    )


def get_trip_country_codes_by_trip(
    *,
    session: Session,
    user_id: UUID,
) -> dict[UUID, set[str]]:
    """Return distinct country codes explicitly associated with each Trip.

    Country visits and city visits both contribute.

    Only associations between a user-owned Trip and a
    user-owned visit are considered.
    """

    countries_by_trip: dict[UUID, set[str]] = defaultdict(set)

    country_rows = session.execute(
        select(
            TripCountryVisit.trip_id,
            CountryVisit.country_code,
        )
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

    for trip_id, country_code in country_rows:
        countries_by_trip[trip_id].add(country_code)

    city_rows = session.execute(
        select(
            TripCityVisit.trip_id,
            City.country_code,
        )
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

    for trip_id, country_code in city_rows:
        countries_by_trip[trip_id].add(country_code)

    return dict(countries_by_trip)


def get_trip_flight_ids_by_trip(
    *,
    session: Session,
    user_id: UUID,
    flown_only: bool = False,
) -> dict[UUID, set[UUID]]:
    """Return distinct explicitly associated flight IDs per Trip.

    When flown_only is True, include completed flights only.

    Both the Trip and Flight must belong to the requested user.
    """

    statement = (
        select(
            TripFlight.trip_id,
            TripFlight.flight_id,
        )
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
    )

    if flown_only:
        statement = statement.where(
            Flight.status == "flown",
        )

    rows = session.execute(statement).all()

    flights_by_trip: dict[UUID, set[UUID]] = defaultdict(set)

    for trip_id, flight_id in rows:
        flights_by_trip[trip_id].add(flight_id)

    return dict(flights_by_trip)
