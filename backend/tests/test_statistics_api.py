"""Integration tests for authenticated travel statistics."""

from collections.abc import Generator
from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.security import hash_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app

from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.residence import Residence
from app.models.user import User
from app.models.wishlist_entry import WishlistEntry
from app.models.airport import Airport
from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.flight import Flight
from app.models.trip import Trip

from app.domain.geographic_distance import (
    great_circle_distance_km,
)


TEST_PASSWORD = "correct-password-123"


@pytest.fixture
def statistics_client(
    tmp_path: Path,
) -> Generator[TestClient, None, None]:
    engine = create_database_engine(f"sqlite:///{tmp_path / 'statistics_api.db'}")

    Base.metadata.create_all(engine)

    with Session(engine) as session:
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
                Country(
                    code="JP",
                    name="Japan",
                    alpha3_code="JPN",
                    continent="Asia",
                ),
                Country(
                    code="BR",
                    name="Brazil",
                    alpha3_code="BRA",
                    continent="South America",
                ),
            ]
        )

        first_user = User(
            username="goncalo",
            email="goncalo@example.com",
            display_name="Gonçalo",
            password_hash=hash_password(TEST_PASSWORD),
        )

        second_user = User(
            username="anotheruser",
            email="another@example.com",
            display_name="Another User",
            password_hash=hash_password(TEST_PASSWORD),
        )

        session.add_all([first_user, second_user])
        session.flush()

        # First user:
        #
        # PT: two visits and one residence.
        # ES: one visit.
        # FR: residence only.
        # JP: wishlist only.
        #
        # Expected explored: PT, ES, FR = 3.
        session.add_all(
            [
                CountryVisit(
                    user_id=first_user.id,
                    country_code="PT",
                    started_on=date(2024, 6, 1),
                    ended_on=date(2024, 6, 5),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
                CountryVisit(
                    user_id=first_user.id,
                    country_code="PT",
                    started_on=date(2025, 7, 1),
                    ended_on=date(2025, 7, 10),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
                CountryVisit(
                    user_id=first_user.id,
                    country_code="ES",
                    started_on=date(2025, 3, 1),
                    ended_on=date(2025, 3, 6),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
                Residence(
                    user_id=first_user.id,
                    country_code="PT",
                    started_on=date(2020, 1, 1),
                    ended_on=date(2021, 1, 1),
                    started_on_precision="month",
                    ended_on_precision="month",
                ),
                Residence(
                    user_id=first_user.id,
                    country_code="FR",
                    started_on=date(2022, 1, 1),
                    ended_on=date(2023, 1, 1),
                    started_on_precision="month",
                    ended_on_precision="month",
                ),
                WishlistEntry(
                    user_id=first_user.id,
                    country_code="JP",
                ),
                # A different user's visit must not contribute.
                CountryVisit(
                    user_id=second_user.id,
                    country_code="BR",
                    started_on=date(2025, 8, 1),
                    ended_on=date(2025, 8, 10),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
            ]
        )

        session.commit()

    settings = Settings(
        _env_file=None,
        environment="development",
        csrf_allowed_origins=["http://testserver"],
        secret_key="beenaround-test-secret-key-32-bytes-minimum",
    )

    app = create_app(settings=settings)

    def override_get_db() -> Generator[Session, None, None]:
        with Session(engine) as session:
            yield session

    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_settings] = lambda: settings

    with TestClient(app) as client:
        yield client

    app.dependency_overrides.clear()
    engine.dispose()


def login_web(
    client: TestClient,
    username: str = "goncalo",
) -> None:
    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": username,
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200


def login_mobile(
    client: TestClient,
    username: str = "goncalo",
) -> dict[str, str]:
    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": username,
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    return {
        "Authorization": (f"Bearer {response.json()['access_token']}"),
    }


def test_geographic_coverage_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/geography/coverage")

    assert response.status_code == 401


def test_geographic_coverage_counts_unique_explored_countries(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/coverage")

    assert response.status_code == 200

    payload = response.json()

    assert payload["world"] == {
        "explored": 3,
        "total": 5,
        "percentage": 60.0,
    }

    continents = {item["name"]: item for item in payload["continents"]}

    assert continents == {
        "Asia": {
            "name": "Asia",
            "explored": 0,
            "total": 1,
            "percentage": 0.0,
        },
        "Europe": {
            "name": "Europe",
            "explored": 3,
            "total": 3,
            "percentage": 100.0,
        },
        "South America": {
            "name": "South America",
            "explored": 0,
            "total": 1,
            "percentage": 0.0,
        },
    }


def test_geographic_coverage_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client, username="anotheruser")

    response = statistics_client.get("/api/v1/statistics/geography/coverage")

    assert response.status_code == 200

    payload = response.json()

    assert payload["world"] == {
        "explored": 1,
        "total": 5,
        "percentage": 20.0,
    }

    continents = {item["name"]: item for item in payload["continents"]}

    assert continents["Europe"]["explored"] == 0
    assert continents["Asia"]["explored"] == 0
    assert continents["South America"]["explored"] == 1


def test_geographic_coverage_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/geography/coverage",
        headers=headers,
    )

    assert response.status_code == 200
    assert response.json()["world"]["explored"] == 3


def seed_overview_records(
    client: TestClient,
) -> None:
    """Add travel records used by Overview integration tests."""

    override = client.app.dependency_overrides[get_db]

    session_generator = override()

    try:
        session = next(session_generator)

        first_user = session.query(User).filter_by(username="goncalo").one()

        second_user = session.query(User).filter_by(username="anotheruser").one()

        session.add_all(
            [
                City(
                    id=2267057,
                    country_code="PT",
                    name="Lisbon",
                    ascii_name="Lisbon",
                    latitude=38.7167,
                    longitude=-9.1333,
                    population=517802,
                    feature_code="PPLC",
                ),
                City(
                    id=2735943,
                    country_code="PT",
                    name="Porto",
                    ascii_name="Porto",
                    latitude=41.1496,
                    longitude=-8.6109,
                    population=249633,
                    feature_code="PPLA",
                ),
                City(
                    id=2988507,
                    country_code="FR",
                    name="Paris",
                    ascii_name="Paris",
                    latitude=48.8534,
                    longitude=2.3488,
                    population=2138551,
                    feature_code="PPLC",
                ),
                Airport(
                    id=1,
                    ident="LPPT",
                    iata_code="LIS",
                    icao_code="LPPT",
                    name="Lisbon Airport",
                    country_code="PT",
                    latitude=38.7742,
                    longitude=-9.1342,
                    type="large_airport",
                    scheduled_service=True,
                ),
                Airport(
                    id=2,
                    ident="LPPR",
                    iata_code="OPO",
                    icao_code="LPPR",
                    name="Porto Airport",
                    country_code="PT",
                    latitude=41.2481,
                    longitude=-8.6814,
                    type="large_airport",
                    scheduled_service=True,
                ),
                Airport(
                    id=3,
                    ident="UNKNOWN-TEST",
                    name="Airport Without Coordinates",
                    country_code="FR",
                    latitude=None,
                    longitude=None,
                    type="small_airport",
                    scheduled_service=False,
                ),
            ]
        )

        session.flush()

        session.add_all(
            [
                CityVisit(
                    user_id=first_user.id,
                    city_id=2267057,
                    started_on=date(2025, 1, 1),
                    ended_on=date(2025, 1, 2),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
                CityVisit(
                    user_id=first_user.id,
                    city_id=2267057,
                    started_on=date(2025, 2, 1),
                    ended_on=date(2025, 2, 2),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
                Residence(
                    user_id=first_user.id,
                    country_code="PT",
                    city_id=2267057,
                    started_on=date(2020, 1, 1),
                    ended_on=date(2021, 1, 1),
                    started_on_precision="month",
                    ended_on_precision="month",
                ),
                Residence(
                    user_id=first_user.id,
                    country_code="PT",
                    city_id=2735943,
                    started_on=date(2022, 1, 1),
                    ended_on=date(2023, 1, 1),
                    started_on_precision="month",
                    ended_on_precision="month",
                ),
                CityVisit(
                    user_id=second_user.id,
                    city_id=2988507,
                    started_on=date(2025, 6, 1),
                    ended_on=date(2025, 6, 5),
                    started_on_precision="day",
                    ended_on_precision="day",
                ),
                Trip(
                    user_id=first_user.id,
                    name="Portugal Trip",
                ),
                Trip(
                    user_id=first_user.id,
                    name="Another Trip",
                ),
                Trip(
                    user_id=second_user.id,
                    name="Other User Trip",
                ),
                Flight(
                    user_id=first_user.id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2025, 8, 1),
                    status="flown",
                ),
                Flight(
                    user_id=first_user.id,
                    departure_airport_id=2,
                    arrival_airport_id=1,
                    departure_on=date(2025, 8, 5),
                    status="flown",
                ),
                Flight(
                    user_id=first_user.id,
                    departure_airport_id=1,
                    arrival_airport_id=3,
                    departure_on=date(2025, 9, 1),
                    status="flown",
                ),
                Flight(
                    user_id=first_user.id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2027, 1, 1),
                    status="planned",
                ),
                Flight(
                    user_id=second_user.id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2025, 7, 1),
                    status="flown",
                ),
            ]
        )

        session.commit()

    finally:
        session_generator.close()


def test_statistics_overview_aggregates_personal_history(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["exploration"]["world"] == {
        "explored": 3,
        "total": 5,
        "percentage": 60.0,
    }

    summary = payload["summary"]

    assert summary["countries"] == 3
    assert summary["cities"] == 2
    assert summary["continents"] == 1

    assert summary["flights"] == 3
    assert summary["trips"] == 2

    # Two flown flights have valid coordinates.
    # The third has an airport without coordinates.
    # Planned flights are excluded.
    assert summary["flights_with_distance"] == 2

    single_distance = great_circle_distance_km(
        start_latitude=38.7742,
        start_longitude=-9.1342,
        end_latitude=41.2481,
        end_longitude=-8.6814,
    )

    assert summary["distance_km"] == pytest.approx(
        round(single_distance * 2, 1),
        abs=0.1,
    )


def test_statistics_overview_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/overview")

    assert response.status_code == 200

    summary = response.json()["summary"]

    assert summary["countries"] == 1
    assert summary["cities"] == 1
    assert summary["continents"] == 1

    assert summary["flights"] == 1
    assert summary["trips"] == 1

    assert summary["flights_with_distance"] == 1


def test_statistics_overview_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/overview")

    assert response.status_code == 401


def test_statistics_overview_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/overview",
        headers=headers,
    )

    assert response.status_code == 200

    assert response.json()["summary"]["flights"] == 3


def test_statistics_timeline_uses_first_recorded_visits(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/timeline")

    assert response.status_code == 200

    assert response.json() == {
        "years": [
            {
                "year": 2024,
                "new_countries": 1,
                "new_cities": 0,
                "flights": 0,
                "trips": 0,
            },
            {
                "year": 2025,
                "new_countries": 1,
                "new_cities": 0,
                "flights": 0,
                "trips": 0,
            },
        ]
    }


def test_statistics_timeline_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/timeline")

    assert response.status_code == 200

    assert response.json() == {
        "years": [
            {
                "year": 2025,
                "new_countries": 1,
                "new_cities": 0,
                "flights": 0,
                "trips": 0,
            }
        ]
    }


def test_statistics_timeline_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/timeline")

    assert response.status_code == 401


def test_statistics_timeline_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/timeline",
        headers=headers,
    )

    assert response.status_code == 200

    years = response.json()["years"]

    assert [item["year"] for item in years] == [
        2024,
        2025,
    ]


def test_statistics_timeline_counts_flights_and_dated_trips(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    # Add dated Trips and a completed flight in another year.
    # The existing Trips without start dates must not be
    # assigned to any year.
    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = (
            session.query(User)
            .filter_by(
                username="goncalo",
            )
            .one()
        )

        session.add_all(
            [
                Trip(
                    user_id=user.id,
                    name="Trip with year precision",
                    started_on=date(2024, 1, 1),
                    started_on_precision="year",
                ),
                Trip(
                    user_id=user.id,
                    name="Trip with day precision",
                    started_on=date(2026, 6, 10),
                    started_on_precision="day",
                ),
                Flight(
                    user_id=user.id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2026, 6, 10),
                    status="flown",
                ),
            ]
        )

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/timeline")

    assert response.status_code == 200

    years = {item["year"]: item for item in response.json()["years"]}

    assert years[2024] == {
        "year": 2024,
        "new_countries": 1,
        "new_cities": 0,
        "flights": 0,
        "trips": 1,
    }

    assert years[2025] == {
        "year": 2025,
        "new_countries": 1,
        "new_cities": 1,
        "flights": 3,
        "trips": 0,
    }

    assert years[2026] == {
        "year": 2026,
        "new_countries": 0,
        "new_cities": 0,
        "flights": 1,
        "trips": 1,
    }

    # The planned flight from the Overview fixture is dated 2027.
    # Planned flights must not contribute to the timeline.
    assert 2027 not in years


def test_statistics_timeline_counts_first_city_visits_only(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/timeline")

    assert response.status_code == 200

    years = {item["year"]: item for item in response.json()["years"]}

    # Lisbon has two explicit visits in 2025.
    # It must count as one newly visited city.
    assert years[2025]["new_cities"] == 1

    # Lisbon has an earlier residence in 2020.
    # Porto has a residence starting in 2022.
    # Neither residence contributes to the timeline.
    assert 2020 not in years
    assert 2022 not in years

    # Paris belongs to another user.
    # It cannot increase this user's New Cities count.
    assert years[2025]["new_cities"] == 1


def test_statistics_geography_highlights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json() == {
        "geography": {
            "most_visited_country": {
                "country_code": "PT",
                "country_name": "Portugal",
                "visit_count": 2,
            },
            "most_visited_city": {
                "city_id": 2267057,
                "city_name": "Lisbon",
                "country_code": "PT",
                "visit_count": 2,
            },
            "countries_lived_in": 2,
        }
    }


def test_statistics_geography_highlights_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json() == {
        "geography": {
            "most_visited_country": {
                "country_code": "BR",
                "country_name": "Brazil",
                "visit_count": 1,
            },
            "most_visited_city": {
                "city_id": 2988507,
                "city_name": "Paris",
                "country_code": "FR",
                "visit_count": 1,
            },
            "countries_lived_in": 0,
        }
    }


def test_statistics_highlights_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 401


def test_statistics_highlights_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/highlights",
        headers=headers,
    )

    assert response.status_code == 200

    assert response.json()["geography"]["countries_lived_in"] == 2
