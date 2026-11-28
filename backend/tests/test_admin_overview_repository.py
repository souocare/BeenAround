"""Tests for instance-wide administrative aggregate queries."""

from collections.abc import Generator
from datetime import UTC, date, datetime, timedelta
from pathlib import Path
from uuid import uuid4

import pytest
from sqlalchemy.orm import Session

from app.db import model_registry  # noqa: F401
from app.db.base import Base
from app.db.session import create_database_engine
from app.models.airline import Airline
from app.models.airport import Airport
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.flight import Flight
from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight
from app.models.user import User
from app.repositories.admin_overview import (
    TravelRecordAggregates,
    UserAggregates,
    get_travel_record_aggregates,
    get_user_aggregates,
)
from app.repositories.auth_sessions import AuthSessionRepository

NOW = datetime(2026, 11, 27, 12, 0, tzinfo=UTC)


@pytest.fixture
def session(tmp_path: Path) -> Generator[Session, None, None]:
    """Provide an isolated SQLite database with foreign keys enabled."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'admin_overview.db'}")

    try:
        Base.metadata.create_all(engine)

        with Session(engine) as db_session:
            yield db_session
    finally:
        engine.dispose()


def create_user(
    session: Session,
    *,
    username: str,
    is_active: bool = True,
    is_admin: bool = False,
) -> User:
    """Insert a user for aggregate testing."""

    user = User(
        username=username,
        password_hash="unused-test-password-hash",
        is_active=is_active,
        is_admin=is_admin,
    )

    session.add(user)
    session.flush()

    return user


def create_auth_session(
    session: Session,
    *,
    user: User,
    session_type: AuthSessionType = AuthSessionType.WEB,
    expires_at: datetime = NOW + timedelta(days=1),
    revoked_at: datetime | None = None,
) -> AuthSession:
    """Insert a persistent authentication session."""

    auth_session = AuthSession(
        user_id=user.id,
        session_type=session_type,
        credential_hash=uuid4().hex,
        expires_at=expires_at,
        revoked_at=revoked_at,
        last_used_at=NOW - timedelta(hours=1),
    )

    session.add(auth_session)
    session.flush()

    return auth_session


# ---------------------------------------------------------------------------
# User aggregates
# ---------------------------------------------------------------------------


def test_user_aggregates_for_empty_database(
    session: Session,
) -> None:
    assert get_user_aggregates(session) == UserAggregates(
        registered_count=0,
        active_count=0,
        inactive_count=0,
        admin_count=0,
        active_admin_count=0,
    )


def test_user_aggregates_include_all_account_types(
    session: Session,
) -> None:
    create_user(
        session,
        username="active_admin",
        is_admin=True,
    )

    create_user(
        session,
        username="inactive_admin",
        is_admin=True,
        is_active=False,
    )

    create_user(
        session,
        username="active_user",
    )

    create_user(
        session,
        username="inactive_user",
        is_active=False,
    )

    assert get_user_aggregates(session) == UserAggregates(
        registered_count=4,
        active_count=2,
        inactive_count=2,
        admin_count=2,
        active_admin_count=1,
    )


def test_user_aggregates_with_only_inactive_accounts(
    session: Session,
) -> None:
    create_user(
        session,
        username="inactive_user",
        is_active=False,
    )

    assert get_user_aggregates(session) == UserAggregates(
        registered_count=1,
        active_count=0,
        inactive_count=1,
        admin_count=0,
        active_admin_count=0,
    )


def test_user_aggregates_reflect_account_changes(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    assert get_user_aggregates(session).active_count == 1
    assert get_user_aggregates(session).admin_count == 0

    user.is_admin = True
    session.flush()

    assert get_user_aggregates(session).active_admin_count == 1

    user.is_active = False
    session.flush()

    assert get_user_aggregates(session) == UserAggregates(
        registered_count=1,
        active_count=0,
        inactive_count=1,
        admin_count=1,
        active_admin_count=0,
    )


# ---------------------------------------------------------------------------
# Session aggregates
# ---------------------------------------------------------------------------


def test_active_session_count_for_empty_database(
    session: Session,
) -> None:
    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_includes_web_and_mobile(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    create_auth_session(
        session,
        user=user,
        session_type=AuthSessionType.WEB,
    )

    create_auth_session(
        session,
        user=user,
        session_type=AuthSessionType.MOBILE,
    )

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 2


def test_active_session_count_includes_multiple_users(
    session: Session,
) -> None:
    first_user = create_user(
        session,
        username="first_user",
    )

    second_user = create_user(
        session,
        username="second_user",
    )

    create_user(
        session,
        username="user_without_sessions",
    )

    create_auth_session(session, user=first_user)
    create_auth_session(session, user=first_user)
    create_auth_session(session, user=second_user)

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 3


@pytest.mark.parametrize(
    "expiration_offset",
    [
        timedelta(days=-1),
        timedelta(microseconds=-1),
        timedelta(0),
    ],
)
def test_active_session_count_excludes_expired_sessions(
    session: Session,
    expiration_offset: timedelta,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    create_auth_session(
        session,
        user=user,
        expires_at=NOW + expiration_offset,
    )

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_includes_session_just_before_expiry(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    create_auth_session(
        session,
        user=user,
        expires_at=NOW + timedelta(microseconds=1),
    )

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 1


@pytest.mark.parametrize(
    "session_type",
    [
        AuthSessionType.WEB,
        AuthSessionType.MOBILE,
    ],
)
def test_active_session_count_excludes_revoked_sessions(
    session: Session,
    session_type: AuthSessionType,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    create_auth_session(
        session,
        user=user,
        session_type=session_type,
        revoked_at=NOW - timedelta(minutes=1),
    )

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_excludes_inactive_accounts(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="inactive_user",
        is_active=False,
    )

    create_auth_session(session, user=user)

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_excludes_inactive_administrators(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="inactive_admin",
        is_active=False,
        is_admin=True,
    )

    create_auth_session(session, user=user)

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_handles_mixed_session_states(
    session: Session,
) -> None:
    active_user = create_user(
        session,
        username="active_user",
    )

    inactive_user = create_user(
        session,
        username="inactive_user",
        is_active=False,
    )

    create_auth_session(
        session,
        user=active_user,
        session_type=AuthSessionType.WEB,
    )

    create_auth_session(
        session,
        user=active_user,
        session_type=AuthSessionType.MOBILE,
    )

    create_auth_session(
        session,
        user=active_user,
        expires_at=NOW - timedelta(days=1),
    )

    create_auth_session(
        session,
        user=active_user,
        revoked_at=NOW,
    )

    create_auth_session(
        session,
        user=inactive_user,
    )

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 2


def test_active_session_count_reflects_revocation(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    auth_session = create_auth_session(
        session,
        user=user,
    )

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 1

    auth_session.revoked_at = NOW
    session.flush()

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_reflects_account_deactivation(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    create_auth_session(session, user=user)

    repository = AuthSessionRepository(session)

    assert repository.count_active_sessions(now=NOW) == 1

    user.is_active = False
    session.flush()

    assert repository.count_active_sessions(now=NOW) == 0


def test_active_session_count_matches_personal_session_listing(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="regular_user",
    )

    create_auth_session(session, user=user)

    create_auth_session(
        session,
        user=user,
        session_type=AuthSessionType.MOBILE,
    )

    create_auth_session(
        session,
        user=user,
        expires_at=NOW,
    )

    create_auth_session(
        session,
        user=user,
        revoked_at=NOW,
    )

    repository = AuthSessionRepository(session)

    personal_sessions = repository.list_active_by_user(
        user_id=user.id,
        now=NOW,
    )

    assert len(personal_sessions) == 2
    assert repository.count_active_sessions(now=NOW) == len(personal_sessions)


# ---------------------------------------------------------------------------
# Travel record aggregates
# ---------------------------------------------------------------------------


def test_travel_record_aggregates_for_empty_database(
    session: Session,
) -> None:
    assert get_travel_record_aggregates(session) == TravelRecordAggregates(
        country_visits_count=0,
        city_visits_count=0,
        flights_count=0,
        trips_count=0,
    )


# ---------------------------------------------------------------------------
# Transaction behaviour
# ---------------------------------------------------------------------------


def test_aggregate_queries_do_not_commit_pending_changes(
    session: Session,
) -> None:
    user = create_user(
        session,
        username="uncommitted_user",
    )

    create_auth_session(
        session,
        user=user,
    )

    repository = AuthSessionRepository(session)

    assert get_user_aggregates(session).registered_count == 1
    assert repository.count_active_sessions(now=NOW) == 1

    get_travel_record_aggregates(session)

    session.rollback()

    assert get_user_aggregates(session).registered_count == 0
    assert repository.count_active_sessions(now=NOW) == 0


@pytest.fixture
def travel_catalog(session: Session) -> None:
    """Populate shared geographic and aviation reference data."""

    session.add_all(
        [
            Country(
                code="PT",
                name="Portugal",
                alpha3_code="PRT",
                continent="Europe",
            ),
            Country(
                code="ES",
                name="Spain",
                alpha3_code="ESP",
                continent="Europe",
            ),
            Country(
                code="FR",
                name="France",
                alpha3_code="FRA",
                continent="Europe",
            ),
        ]
    )
    session.flush()

    session.add_all(
        [
            City(
                id=1,
                country_code="PT",
                name="Lisbon",
                latitude=38.72,
                longitude=-9.14,
                feature_code="PPLC",
            ),
            City(
                id=2,
                country_code="ES",
                name="Madrid",
                latitude=40.42,
                longitude=-3.70,
                feature_code="PPLC",
            ),
            City(
                id=3,
                country_code="FR",
                name="Paris",
                latitude=48.86,
                longitude=2.35,
                feature_code="PPLC",
            ),
            Airport(
                id=1,
                ident="LPPT",
                iata_code="LIS",
                name="Lisbon Airport",
                country_code="PT",
                type="large_airport",
                scheduled_service=True,
            ),
            Airport(
                id=2,
                ident="LEMD",
                iata_code="MAD",
                name="Madrid Airport",
                country_code="ES",
                type="large_airport",
                scheduled_service=True,
            ),
            Airport(
                id=3,
                ident="LFPG",
                iata_code="CDG",
                name="Paris Airport",
                country_code="FR",
                type="large_airport",
                scheduled_service=True,
            ),
            Airline(
                id=1,
                name="Test Airline",
                iata_code="TA",
            ),
        ]
    )
    session.flush()


def test_travel_aggregates_exclude_shared_catalogs(
    session: Session,
    travel_catalog: None,
) -> None:
    assert get_travel_record_aggregates(session) == TravelRecordAggregates(
        country_visits_count=0,
        city_visits_count=0,
        flights_count=0,
        trips_count=0,
    )


def test_travel_aggregates_count_all_users_and_records(
    session: Session,
    travel_catalog: None,
) -> None:
    active_user = create_user(
        session,
        username="active_traveller",
    )
    inactive_user = create_user(
        session,
        username="inactive_traveller",
        is_active=False,
    )

    visit_dates = {
        "started_on": date(2026, 5, 1),
        "ended_on": date(2026, 5, 5),
        "started_on_precision": "day",
        "ended_on_precision": "day",
    }

    country_visits = [
        CountryVisit(
            user_id=active_user.id,
            country_code="PT",
            **visit_dates,
        ),
        CountryVisit(
            user_id=active_user.id,
            country_code="PT",
            started_on=date(2026, 6, 1),
            ended_on=date(2026, 6, 5),
            started_on_precision="day",
            ended_on_precision="day",
        ),
        CountryVisit(
            user_id=active_user.id,
            country_code="ES",
            **visit_dates,
        ),
        CountryVisit(
            user_id=inactive_user.id,
            country_code="PT",
            **visit_dates,
        ),
        CountryVisit(
            user_id=inactive_user.id,
            country_code="ES",
            **visit_dates,
        ),
    ]

    session.add_all(country_visits)
    session.flush()

    city_visits = [
        CityVisit(
            user_id=active_user.id,
            city_id=1,
            country_visit_id=country_visits[0].id,
            **visit_dates,
        ),
        CityVisit(
            user_id=active_user.id,
            city_id=1,
            country_visit_id=country_visits[1].id,
            started_on=date(2026, 6, 1),
            ended_on=date(2026, 6, 5),
            started_on_precision="day",
            ended_on_precision="day",
        ),
        CityVisit(
            user_id=active_user.id,
            city_id=2,
            country_visit_id=country_visits[2].id,
            **visit_dates,
        ),
        CityVisit(
            user_id=active_user.id,
            city_id=3,
            **visit_dates,
        ),
        CityVisit(
            user_id=inactive_user.id,
            city_id=1,
            country_visit_id=country_visits[3].id,
            **visit_dates,
        ),
    ]

    flights = [
        Flight(
            user_id=active_user.id,
            departure_airport_id=1,
            arrival_airport_id=2,
            airline_id=1,
            departure_on=date(2026, 5, 1),
            status="flown",
        ),
        Flight(
            user_id=active_user.id,
            departure_airport_id=2,
            arrival_airport_id=1,
            departure_on=date(2027, 5, 5),
            status="planned",
        ),
        Flight(
            user_id=inactive_user.id,
            departure_airport_id=1,
            arrival_airport_id=2,
            departure_on=date(2026, 5, 1),
            status="flown",
        ),
    ]

    trips = [
        Trip(
            user_id=active_user.id,
            name="First Trip",
        ),
        Trip(
            user_id=active_user.id,
            name="Second Trip",
        ),
        Trip(
            user_id=inactive_user.id,
            name="Inactive User Trip",
        ),
    ]

    session.add_all(city_visits + flights + trips)
    session.flush()

    assert get_travel_record_aggregates(session) == TravelRecordAggregates(
        country_visits_count=5,
        city_visits_count=5,
        flights_count=3,
        trips_count=3,
    )

    # Associate the same records with multiple Trips.
    for trip in trips[:2]:
        session.add_all(
            [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=country_visits[0].id,
                ),
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=city_visits[0].id,
                ),
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flights[0].id,
                ),
            ]
        )

    session.flush()

    # Trip associations must not inflate independent record counts.
    assert get_travel_record_aggregates(session) == TravelRecordAggregates(
        country_visits_count=5,
        city_visits_count=5,
        flights_count=3,
        trips_count=3,
    )


def test_travel_aggregates_reflect_trip_deletion(
    session: Session,
    travel_catalog: None,
) -> None:
    user = create_user(
        session,
        username="traveller",
    )

    country_visit = CountryVisit(
        user_id=user.id,
        country_code="PT",
        started_on=date(2026, 5, 1),
        ended_on=date(2026, 5, 5),
        started_on_precision="day",
        ended_on_precision="day",
    )

    trip = Trip(
        user_id=user.id,
        name="Portugal Trip",
    )

    session.add_all([country_visit, trip])
    session.flush()

    session.add(
        TripCountryVisit(
            trip_id=trip.id,
            country_visit_id=country_visit.id,
        )
    )
    session.flush()

    assert get_travel_record_aggregates(session) == TravelRecordAggregates(
        country_visits_count=1,
        city_visits_count=0,
        flights_count=0,
        trips_count=1,
    )

    session.delete(trip)
    session.flush()

    assert get_travel_record_aggregates(session) == TravelRecordAggregates(
        country_visits_count=1,
        city_visits_count=0,
        flights_count=0,
        trips_count=0,
    )


def test_travel_aggregates_do_not_commit_pending_records(
    session: Session,
    travel_catalog: None,
) -> None:
    user = create_user(
        session,
        username="traveller",
    )
    session.commit()

    session.add(
        Trip(
            user_id=user.id,
            name="Uncommitted Trip",
        )
    )
    session.flush()

    assert get_travel_record_aggregates(session).trips_count == 1

    session.rollback()

    assert get_travel_record_aggregates(session).trips_count == 0
