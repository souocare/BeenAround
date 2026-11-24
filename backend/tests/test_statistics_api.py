"""Integration tests for authenticated travel statistics."""

from collections.abc import Generator
from datetime import date, time
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session
from sqlalchemy import select
from sqlalchemy import func
from contextlib import contextmanager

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
from app.models.airline import Airline
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight
from app.services.statistics_aviation_overview import (
    count_airlines_flown,
    count_airports_used,
    count_routes_flown,
)
from app.services.statistics_aviation_flight_records import (
    get_distance_flight_records,
)

from app.domain.geographic_distance import (
    great_circle_distance_km,
)
from app.services.statistics_trip_duration_records import (
    get_trip_duration_records,
)
from app.services.statistics_trip_association_records import (
    get_most_countries_trip,
    get_most_flown_flights_trip,
)
from app.services.statistics_trip_association_records import (
    get_trip_country_codes_by_trip,
    get_trip_flight_ids_by_trip,
)
from app.services.statistics_trip_insights import _average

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

    assert response.json()["geography"] == {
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

    assert response.json()["geography"] == {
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


def test_statistics_aviation_highlights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    aviation = response.json()["aviation"]

    assert aviation["most_used_airport"] == {
        "airport_id": 1,
        "airport_name": "Lisbon Airport",
        "country_code": "PT",
        "iata_code": "LIS",
        "icao_code": "LPPT",
        "movement_count": 3,
    }

    # No completed flight has an airline assigned.
    assert aviation["most_flown_airline"] is None

    longest_flight = aviation["longest_flight"]

    assert longest_flight is not None

    assert {
        longest_flight["departure_airport_code"],
        longest_flight["arrival_airport_code"],
    } == {"LIS", "OPO"}

    assert longest_flight["distance_km"] == 277.8


def test_statistics_aviation_highlights_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    aviation = response.json()["aviation"]

    assert aviation["most_used_airport"] == {
        "airport_id": 1,
        "airport_name": "Lisbon Airport",
        "country_code": "PT",
        "iata_code": "LIS",
        "icao_code": "LPPT",
        "movement_count": 1,
    }

    assert aviation["most_flown_airline"] is None

    assert aviation["longest_flight"] is not None
    assert aviation["longest_flight"]["distance_km"] == 277.8


def test_statistics_aviation_highlights_groups_airline_names(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = session.query(User).filter_by(username="goncalo").one()

        airline = Airline(
            name="Ryanair",
            iata_code="FR",
        )

        session.add(airline)
        session.flush()

        # First completed flight: airline selected from catalog.
        catalog_flight = (
            session.query(Flight)
            .filter_by(
                user_id=user.id,
                departure_on=date(2025, 8, 1),
            )
            .one()
        )

        catalog_flight.airline_id = airline.id

        # Second completed flight: manually entered airline.
        manual_flight = (
            session.query(Flight)
            .filter_by(
                user_id=user.id,
                departure_on=date(2025, 8, 5),
            )
            .one()
        )

        manual_flight.airline_name = "RYANAIR"

        # Third completed flight has no airline.
        # It must not participate in the ranking.

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    most_flown_airline = response.json()["aviation"]["most_flown_airline"]

    assert most_flown_airline is not None
    assert most_flown_airline["airline_name"].casefold() == "ryanair"
    assert most_flown_airline["flight_count"] == 2


def test_statistics_aviation_highlights_without_flights(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["aviation"] == {
        "most_used_airport": None,
        "most_flown_airline": None,
        "longest_flight": None,
    }


def test_statistics_trips_highlights_without_eligible_trips(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"] == {
        "most_destinations_trip": None,
        "most_flights_trip": None,
        "longest_trip": None,
    }


def test_statistics_trips_highlights_longest_trip(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = session.query(User).filter_by(username="goncalo").one()

        short_trip = Trip(
            user_id=user.id,
            name="Weekend",
            started_on=date(2025, 5, 10),
            started_on_precision="day",
            ended_on=date(2025, 5, 11),
            ended_on_precision="day",
        )

        long_trip = Trip(
            user_id=user.id,
            name="Summer Holiday",
            started_on=date(2025, 7, 1),
            started_on_precision="day",
            ended_on=date(2025, 7, 10),
            ended_on_precision="day",
        )

        session.add_all([short_trip, long_trip])
        session.flush()

        expected_trip_id = str(long_trip.id)

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"]["longest_trip"] == {
        "trip_id": expected_trip_id,
        "trip_name": "Summer Holiday",
        "duration_days": 10,
    }


def test_statistics_trips_highlights_excludes_partial_dates(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = session.query(User).filter_by(username="goncalo").one()

        trip = Trip(
            user_id=user.id,
            name="Approximate Trip",
            started_on=date(2024, 1, 1),
            started_on_precision="year",
            ended_on=date(2025, 1, 1),
            ended_on_precision="year",
        )

        session.add(trip)
        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"]["longest_trip"] is None


def test_statistics_trips_highlights_counts_distinct_destinations(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = session.query(User).filter_by(username="goncalo").one()

        trip = Trip(
            user_id=user.id,
            name="Portugal and Spain",
        )

        session.add(trip)
        session.flush()

        # Portugal has two country visits in the base fixture.
        portugal_visits = session.scalars(
            select(CountryVisit).where(
                CountryVisit.user_id == user.id,
                CountryVisit.country_code == "PT",
            )
        ).all()

        spain_visit = session.scalars(
            select(CountryVisit).where(
                CountryVisit.user_id == user.id,
                CountryVisit.country_code == "ES",
            )
        ).one()

        # Lisbon has two visits in seed_overview_records().
        lisbon_visits = session.scalars(
            select(CityVisit).where(
                CityVisit.user_id == user.id,
                CityVisit.city_id == 2267057,
            )
        ).all()

        assert len(portugal_visits) == 2
        assert len(lisbon_visits) == 2

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=visit.id,
                )
                for visit in portugal_visits
            ]
            + [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=spain_visit.id,
                )
            ]
            + [
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=visit.id,
                )
                for visit in lisbon_visits
            ]
        )

        expected_trip_id = str(trip.id)

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"]["most_destinations_trip"] == {
        "trip_id": expected_trip_id,
        "trip_name": "Portugal and Spain",
        "destination_count": 2,
    }


def test_statistics_trips_highlights_counts_distinct_cities(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = session.query(User).filter_by(username="goncalo").one()

        trip = Trip(
            user_id=user.id,
            name="Portuguese Cities",
        )

        porto_visit = CityVisit(
            user_id=user.id,
            city_id=2735943,
            started_on=date(2025, 3, 10),
            ended_on=date(2025, 3, 12),
            started_on_precision="day",
            ended_on_precision="day",
        )

        session.add_all([trip, porto_visit])
        session.flush()

        lisbon_visit = session.scalars(
            select(CityVisit).where(
                CityVisit.user_id == user.id,
                CityVisit.city_id == 2267057,
            )
        ).first()

        portugal_visit = session.scalars(
            select(CountryVisit).where(
                CountryVisit.user_id == user.id,
                CountryVisit.country_code == "PT",
            )
        ).first()

        assert lisbon_visit is not None
        assert portugal_visit is not None

        session.add_all(
            [
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=lisbon_visit.id,
                ),
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=porto_visit.id,
                ),
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=portugal_visit.id,
                ),
            ]
        )

        expected_trip_id = str(trip.id)

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"]["most_destinations_trip"] == {
        "trip_id": expected_trip_id,
        "trip_name": "Portuguese Cities",
        "destination_count": 2,
    }


def test_statistics_trips_highlights_counts_associated_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]
    session_generator = override()

    try:
        session = next(session_generator)

        user = session.query(User).filter_by(username="goncalo").one()

        trip = Trip(
            user_id=user.id,
            name="Flight Collection",
        )

        session.add(trip)
        session.flush()

        flights = session.scalars(
            select(Flight).where(Flight.user_id == user.id).order_by(Flight.departure_on)
        ).all()

        assert len(flights) == 4

        # Two completed flights and one planned flight.
        selected_flights = [
            flight
            for flight in flights
            if flight.departure_on
            in {
                date(2025, 8, 1),
                date(2025, 8, 5),
                date(2027, 1, 1),
            }
        ]

        assert len(selected_flights) == 3

        session.add_all(
            [
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flight.id,
                )
                for flight in selected_flights
            ]
        )

        expected_trip_id = str(trip.id)

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"]["most_flights_trip"] == {
        "trip_id": expected_trip_id,
        "trip_name": "Flight Collection",
        "flight_count": 3,
    }


def test_statistics_geography_rankings(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/rankings")

    assert response.status_code == 200

    assert response.json() == {
        "countries": [
            {
                "country_code": "PT",
                "country_name": "Portugal",
                "visit_count": 2,
            },
            {
                "country_code": "ES",
                "country_name": "Spain",
                "visit_count": 1,
            },
        ],
        "cities": [
            {
                "city_id": 2267057,
                "city_name": "Lisbon",
                "country_code": "PT",
                "country_name": "Portugal",
                "visit_count": 2,
            },
        ],
    }


def test_statistics_geography_rankings_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/geography/rankings")

    assert response.status_code == 200

    assert response.json() == {
        "countries": [
            {
                "country_code": "BR",
                "country_name": "Brazil",
                "visit_count": 1,
            },
        ],
        "cities": [
            {
                "city_id": 2988507,
                "city_name": "Paris",
                "country_code": "FR",
                "country_name": "France",
                "visit_count": 1,
            },
        ],
    }


def test_statistics_geography_rankings_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/geography/rankings")

    assert response.status_code == 401


def test_statistics_geography_rankings_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/geography/rankings",
        headers=headers,
    )

    assert response.status_code == 200

    assert len(response.json()["countries"]) == 2


def test_statistics_geography_rankings_country_limit_and_ties(
    statistics_client: TestClient,
) -> None:
    """Rank countries by visits, then ISO code, limited to five."""

    db_generator = statistics_client.app.dependency_overrides[get_db]()
    session = next(db_generator)

    try:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None

        additional_countries = [
            ("AT", "Austria", "AUT"),
            ("BE", "Belgium", "BEL"),
            ("CH", "Switzerland", "CHE"),
            ("DE", "Germany", "DEU"),
            ("IT", "Italy", "ITA"),
            ("NL", "Netherlands", "NLD"),
        ]

        for index, (code, name, alpha3) in enumerate(additional_countries):
            session.add(
                Country(
                    code=code,
                    name=name,
                    alpha3_code=alpha3,
                    continent="Europe",
                )
            )

            visit_date = date(2023, 1, index + 1)

            session.add(
                CountryVisit(
                    user_id=user.id,
                    country_code=code,
                    started_on=visit_date,
                    ended_on=visit_date,
                    started_on_precision="day",
                    ended_on_precision="day",
                )
            )

        session.commit()

    finally:
        db_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/rankings")

    assert response.status_code == 200

    countries = response.json()["countries"]

    assert len(countries) == 5

    assert [(country["country_code"], country["visit_count"]) for country in countries] == [
        ("PT", 2),
        ("AT", 1),
        ("BE", 1),
        ("CH", 1),
        ("DE", 1),
    ]


def test_statistics_geography_rankings_city_limit_and_ties(
    statistics_client: TestClient,
) -> None:
    """Rank cities by visits, then city ID, limited to five."""

    seed_overview_records(statistics_client)

    session_generator = statistics_client.app.dependency_overrides[get_db]()

    try:
        session = next(session_generator)

        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None

        additional_cities = [
            (1000001, "Test City A"),
            (1000002, "Test City B"),
            (1000003, "Test City C"),
            (1000004, "Test City D"),
            (1000005, "Test City E"),
            (1000006, "Test City F"),
        ]

        for index, (city_id, name) in enumerate(additional_cities):
            session.add(
                City(
                    id=city_id,
                    country_code="PT",
                    name=name,
                    ascii_name=name,
                    latitude=38.7,
                    longitude=-9.1,
                    population=1000,
                    feature_code="PPL",
                )
            )

            visit_date = date(2023, 1, index + 1)

            session.add(
                CityVisit(
                    user_id=user.id,
                    city_id=city_id,
                    started_on=visit_date,
                    ended_on=visit_date,
                    started_on_precision="day",
                    ended_on_precision="day",
                )
            )

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/rankings")

    assert response.status_code == 200

    cities = response.json()["cities"]

    assert len(cities) == 5

    assert [(city["city_id"], city["visit_count"]) for city in cities] == [
        (2267057, 2),
        (1000001, 1),
        (1000002, 1),
        (1000003, 1),
        (1000004, 1),
    ]

    # Porto only has a residence, not an explicit CityVisit.
    assert all(city["city_id"] != 2735943 for city in cities)


def test_statistics_geography_milestones_countries(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/milestones")

    assert response.status_code == 200

    data = response.json()

    assert data["first_country"] == {
        "status": "known",
        "destination": {
            "country_code": "PT",
            "country_name": "Portugal",
        },
        "date": "2024-06-01",
        "precision": "day",
        "earliest_possible": "2024-06-01",
        "latest_possible": "2024-06-01",
    }

    assert data["latest_new_country"] == {
        "status": "known",
        "destination": {
            "country_code": "ES",
            "country_name": "Spain",
        },
        "date": "2025-03-01",
        "precision": "day",
        "earliest_possible": "2025-03-01",
        "latest_possible": "2025-03-01",
    }

    # Country visits do not imply city visits.
    assert data["first_city"]["status"] == "unavailable"
    assert data["latest_new_city"]["status"] == "unavailable"


def test_statistics_geography_milestones_cities(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/milestones")

    assert response.status_code == 200

    data = response.json()

    expected_city = {
        "status": "known",
        "destination": {
            "city_id": 2267057,
            "city_name": "Lisbon",
            "country_code": "PT",
            "country_name": "Portugal",
        },
        "date": "2025-01-01",
        "precision": "day",
        "earliest_possible": "2025-01-01",
        "latest_possible": "2025-01-01",
    }

    assert data["first_city"] == expected_city
    assert data["latest_new_city"] == expected_city


def test_statistics_geography_milestones_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/geography/milestones")

    assert response.status_code == 200

    data = response.json()

    assert data["first_country"]["destination"]["country_code"] == "BR"
    assert data["latest_new_country"]["destination"]["country_code"] == "BR"

    assert data["first_city"]["destination"]["city_id"] == 2988507
    assert data["latest_new_city"]["destination"]["city_id"] == 2988507

    assert data["first_country"]["date"] == "2025-08-01"
    assert data["first_city"]["date"] == "2025-06-01"


def test_statistics_geography_milestones_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/geography/milestones")

    assert response.status_code == 401


def test_statistics_geography_milestones_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/geography/milestones",
        headers=headers,
    )

    assert response.status_code == 200
    assert response.json()["first_country"]["status"] == "known"


def test_statistics_geography_milestones_ambiguous_partial_dates(
    statistics_client: TestClient,
) -> None:
    session_generator = statistics_client.app.dependency_overrides[get_db]()

    try:
        session = next(session_generator)

        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None

        session.add(
            CountryVisit(
                user_id=user.id,
                country_code="ES",
                started_on=date(2024, 1, 1),
                ended_on=date(2024, 1, 1),
                started_on_precision="year",
                ended_on_precision="year",
            )
        )

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/milestones")

    assert response.status_code == 200

    data = response.json()

    assert data["first_country"]["status"] == "ambiguous"
    assert data["first_country"]["destination"] is None


def test_statistics_geography_milestones_known_destination_uncertain_date(
    statistics_client: TestClient,
) -> None:
    session_generator = statistics_client.app.dependency_overrides[get_db]()

    try:
        session = next(session_generator)

        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None

        session.add(
            CountryVisit(
                user_id=user.id,
                country_code="PT",
                started_on=date(2024, 1, 1),
                ended_on=date(2024, 1, 1),
                started_on_precision="year",
                ended_on_precision="year",
            )
        )

        session.commit()

    finally:
        session_generator.close()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/milestones")

    assert response.status_code == 200

    first_country = response.json()["first_country"]

    assert first_country["status"] == "known"

    assert first_country["destination"]["country_code"] == "PT"

    assert first_country["date"] is None
    assert first_country["precision"] is None

    assert first_country["earliest_possible"] == "2024-01-01"
    assert first_country["latest_possible"] == "2024-06-01"


def test_geography_personal_details_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 401


def test_geography_personal_details_returns_residences_and_wishlist(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    assert response.json() == {
        "residences": {
            "country_count": 2,
            "city_count": 0,
            "residence_count": 2,
            "countries": [
                {
                    "country_code": "FR",
                    "country_name": "France",
                    "cities": [],
                },
                {
                    "country_code": "PT",
                    "country_name": "Portugal",
                    "cities": [],
                },
            ],
        },
        "wishlist": {
            "country_count": 1,
            "city_count": 0,
            "countries": [
                {
                    "country_code": "JP",
                    "country_name": "Japan",
                },
            ],
            "cities": [],
        },
    }


def test_geography_personal_details_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    assert response.json() == {
        "residences": {
            "country_count": 0,
            "city_count": 0,
            "residence_count": 0,
            "countries": [],
        },
        "wishlist": {
            "country_count": 0,
            "city_count": 0,
            "countries": [],
            "cities": [],
        },
    }


def test_geography_personal_details_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/geography/personal-details",
        headers=headers,
    )

    assert response.status_code == 200

    payload = response.json()

    assert payload["residences"]["country_count"] == 2
    assert payload["residences"]["residence_count"] == 2

    assert payload["wishlist"]["country_count"] == 1
    assert payload["wishlist"]["city_count"] == 0


def test_geography_personal_details_wishlist_does_not_affect_exploration(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    personal_response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    coverage_response = statistics_client.get("/api/v1/statistics/geography/coverage")

    assert personal_response.status_code == 200
    assert coverage_response.status_code == 200

    wishlist_codes = {
        country["country_code"] for country in personal_response.json()["wishlist"]["countries"]
    }

    assert wishlist_codes == {"JP"}

    # The existing fixture explores PT, ES and FR.
    # Japan appears only on the wishlist.
    assert coverage_response.json()["world"]["explored"] == 3


def test_geography_personal_details_counts_repeated_residences_once_per_country(
    statistics_client: TestClient,
) -> None:
    # Reuse the database session configured by statistics_client.
    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        session.add(
            Residence(
                user_id=user_id,
                country_code="PT",
                started_on=date(2018, 1, 1),
                ended_on=date(2019, 1, 1),
                started_on_precision="month",
                ended_on_precision="month",
            )
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    residences = response.json()["residences"]

    assert residences["residence_count"] == 3
    assert residences["country_count"] == 2
    assert residences["city_count"] == 0

    assert [country["country_code"] for country in residences["countries"]] == ["FR", "PT"]


def test_geography_personal_details_counts_explicit_wishlist_countries(
    statistics_client: TestClient,
) -> None:
    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        session.add(
            WishlistEntry(
                user_id=user_id,
                country_code="FR",
            )
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    wishlist = response.json()["wishlist"]

    assert wishlist["country_count"] == 2
    assert wishlist["city_count"] == 0

    assert wishlist["countries"] == [
        {
            "country_code": "FR",
            "country_name": "France",
        },
        {
            "country_code": "JP",
            "country_name": "Japan",
        },
    ]


def test_geography_personal_details_groups_residence_cities_by_country(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    residences = response.json()["residences"]

    assert residences["residence_count"] == 4
    assert residences["country_count"] == 2
    assert residences["city_count"] == 2

    assert residences["countries"] == [
        {
            "country_code": "FR",
            "country_name": "France",
            "cities": [],
        },
        {
            "country_code": "PT",
            "country_name": "Portugal",
            "cities": [
                {
                    "city_id": 2267057,
                    "city_name": "Lisbon",
                },
                {
                    "city_id": 2735943,
                    "city_name": "Porto",
                },
            ],
        },
    ]


def test_geography_personal_details_deduplicates_residence_cities(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        session.add(
            Residence(
                user_id=user_id,
                country_code="PT",
                city_id=2267057,
                started_on=date(2017, 1, 1),
                ended_on=date(2018, 1, 1),
                started_on_precision="month",
                ended_on_precision="month",
            )
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    residences = response.json()["residences"]

    assert residences["residence_count"] == 5
    assert residences["country_count"] == 2
    assert residences["city_count"] == 2

    portugal = next(
        country for country in residences["countries"] if country["country_code"] == "PT"
    )

    assert portugal["cities"] == [
        {
            "city_id": 2267057,
            "city_name": "Lisbon",
        },
        {
            "city_id": 2735943,
            "city_name": "Porto",
        },
    ]


def test_geography_personal_details_counts_explicit_wishlist_cities(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        session.add(
            WishlistEntry(
                user_id=user_id,
                city_id=2988507,
            )
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    wishlist = response.json()["wishlist"]

    assert wishlist["country_count"] == 1
    assert wishlist["city_count"] == 1

    assert wishlist["countries"] == [
        {
            "country_code": "JP",
            "country_name": "Japan",
        }
    ]

    assert wishlist["cities"] == [
        {
            "city_id": 2988507,
            "city_name": "Paris",
            "country_code": "FR",
            "country_name": "France",
        }
    ]


def test_geography_personal_details_keeps_country_and_city_wishlist_entries_separate(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        session.add_all(
            [
                WishlistEntry(
                    user_id=user_id,
                    country_code="PT",
                ),
                WishlistEntry(
                    user_id=user_id,
                    city_id=2267057,
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/geography/personal-details")

    assert response.status_code == 200

    wishlist = response.json()["wishlist"]

    assert wishlist["country_count"] == 2
    assert wishlist["city_count"] == 1

    assert wishlist["countries"] == [
        {
            "country_code": "JP",
            "country_name": "Japan",
        },
        {
            "country_code": "PT",
            "country_name": "Portugal",
        },
    ]

    assert wishlist["cities"] == [
        {
            "city_id": 2267057,
            "city_name": "Lisbon",
            "country_code": "PT",
            "country_name": "Portugal",
        },
    ]


def test_aviation_overview_counts_completed_flight_destinations(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    session_generator = session_override()

    try:
        session = next(session_generator)

        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        assert (
            count_airports_used(
                session=session,
                user_id=user_id,
            )
            == 3
        )

        assert (
            count_airlines_flown(
                session=session,
                user_id=user_id,
            )
            == 0
        )

        assert (
            count_routes_flown(
                session=session,
                user_id=user_id,
            )
            == 2
        )

    finally:
        session_generator.close()


def test_aviation_overview_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 401


def test_aviation_overview_returns_completed_flight_statistics(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    assert response.json() == {
        "airports_used": 3,
        "airlines_flown": 0,
        "routes_flown": 2,
        "flight_time_minutes": 0,
        "flights_with_duration": 0,
    }


def test_aviation_overview_calculates_valid_flight_time(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(Flight.departure_on)
        ).all()

        assert len(flights) == 3

        # LIS -> OPO: 90 minutes.
        flights[0].departure_time = time(10, 0)
        flights[0].arrival_on = flights[0].departure_on
        flights[0].arrival_time = time(11, 30)

        # OPO -> LIS: 60 minutes.
        flights[1].departure_time = time(12, 0)
        flights[1].arrival_on = flights[1].departure_on
        flights[1].arrival_time = time(13, 0)

        # LIS -> airport without timezone.
        # Even with recorded times, its duration is unavailable.
        flights[2].departure_time = time(14, 0)
        flights[2].arrival_on = flights[2].departure_on
        flights[2].arrival_time = time(16, 0)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    assert response.json() == {
        "airports_used": 3,
        "airlines_flown": 0,
        "routes_flown": 2,
        "flight_time_minutes": 150,
        "flights_with_duration": 2,
    }


def test_aviation_overview_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["airports_used"] == 2
    assert payload["airlines_flown"] == 0
    assert payload["routes_flown"] == 1

    assert payload["flight_time_minutes"] == 0
    assert payload["flights_with_duration"] == 0


def test_aviation_overview_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/aviation/overview",
        headers=headers,
    )

    assert response.status_code == 200

    assert response.json() == {
        "airports_used": 3,
        "airlines_flown": 0,
        "routes_flown": 2,
        "flight_time_minutes": 0,
        "flights_with_duration": 0,
    }


def test_aviation_overview_handles_different_airport_timezones(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        destination = session.get(Airport, 3)

        assert lisbon is not None
        assert destination is not None

        lisbon.timezone_id = "Europe/Lisbon"
        destination.timezone_id = "Europe/Paris"

        flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
                Flight.departure_airport_id == 1,
                Flight.arrival_airport_id == 3,
            )
        )

        assert flight is not None

        flight.departure_time = time(10, 0)
        flight.arrival_on = flight.departure_on
        flight.arrival_time = time(13, 0)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["flight_time_minutes"] == 120
    assert payload["flights_with_duration"] == 1


def test_aviation_overview_deduplicates_catalog_and_manual_airlines(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        airline = Airline(
            name="Ryanair",
            iata_code="FR",
            icao_code="RYR",
        )

        session.add(airline)
        session.flush()

        flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(Flight.departure_on)
        ).all()

        assert len(flights) == 3

        # Catalog airline.
        flights[0].airline_id = airline.id

        # Same airline, manually entered with different formatting.
        flights[1].airline_name = "  RYANAIR  "

        # Another airline entered manually.
        flights[2].airline_name = "easyJet"

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["airlines_flown"] == 2

    # Airline information must not affect other aviation metrics.
    assert payload["airports_used"] == 3
    assert payload["routes_flown"] == 2


def test_aviation_overview_excludes_fully_detailed_planned_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert planned_flight is not None

        planned_flight.departure_time = time(10, 0)
        planned_flight.arrival_on = planned_flight.departure_on
        planned_flight.arrival_time = time(11, 30)
        planned_flight.airline_name = "Ryanair"

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    assert response.json() == {
        "airports_used": 3,
        "airlines_flown": 0,
        "routes_flown": 2,
        "flight_time_minutes": 0,
        "flights_with_duration": 0,
    }


def test_aviation_overview_excludes_ambiguous_dst_durations(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
                Flight.departure_airport_id == 1,
                Flight.arrival_airport_id == 2,
            )
        )

        assert flight is not None

        flight.departure_on = date(2025, 10, 26)
        flight.departure_time = time(1, 30)

        flight.arrival_on = date(2025, 10, 26)
        flight.arrival_time = time(3, 30)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["flight_time_minutes"] == 0
    assert payload["flights_with_duration"] == 0

    # The flight still counts toward airport and route statistics.
    assert payload["airports_used"] == 3
    assert payload["routes_flown"] == 2


def test_aviation_overview_excludes_nonexistent_dst_durations(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
                Flight.departure_airport_id == 1,
                Flight.arrival_airport_id == 2,
            )
        )

        assert flight is not None

        flight.departure_on = date(2025, 3, 30)
        flight.departure_time = time(1, 30)

        flight.arrival_on = date(2025, 3, 30)
        flight.arrival_time = time(4, 0)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["flight_time_minutes"] == 0
    assert payload["flights_with_duration"] == 0

    assert payload["airports_used"] == 3
    assert payload["routes_flown"] == 2


def test_aviation_overview_returns_zeroes_without_flights(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/overview")

    assert response.status_code == 200

    assert response.json() == {
        "airports_used": 0,
        "airlines_flown": 0,
        "routes_flown": 0,
        "flight_time_minutes": 0,
        "flights_with_duration": 0,
    }


def test_aviation_rankings_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 401


def test_aviation_rankings_counts_completed_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 200

    payload = response.json()

    assert payload["airports"] == [
        {
            "airport_id": 1,
            "airport_name": "Lisbon Airport",
            "airport_code": "LIS",
            "country_code": "PT",
            "movement_count": 3,
        },
        {
            "airport_id": 2,
            "airport_name": "Porto Airport",
            "airport_code": "OPO",
            "country_code": "PT",
            "movement_count": 2,
        },
        {
            "airport_id": 3,
            "airport_name": "Airport Without Coordinates",
            "airport_code": "UNKNOWN-TEST",
            "country_code": "FR",
            "movement_count": 1,
        },
    ]

    assert payload["airlines"] == []

    assert payload["routes"] == [
        {
            "first_airport": {
                "airport_id": 1,
                "airport_name": "Lisbon Airport",
                "airport_code": "LIS",
                "country_code": "PT",
            },
            "second_airport": {
                "airport_id": 2,
                "airport_name": "Porto Airport",
                "airport_code": "OPO",
                "country_code": "PT",
            },
            "flight_count": 2,
        },
        {
            "first_airport": {
                "airport_id": 1,
                "airport_name": "Lisbon Airport",
                "airport_code": "LIS",
                "country_code": "PT",
            },
            "second_airport": {
                "airport_id": 3,
                "airport_name": "Airport Without Coordinates",
                "airport_code": "UNKNOWN-TEST",
                "country_code": "FR",
            },
            "flight_count": 1,
        },
    ]


def test_aviation_rankings_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 200

    payload = response.json()

    assert [
        (airport["airport_id"], airport["movement_count"]) for airport in payload["airports"]
    ] == [
        (1, 1),
        (2, 1),
    ]

    assert payload["airlines"] == []

    assert len(payload["routes"]) == 1

    assert payload["routes"][0]["flight_count"] == 1


def test_aviation_rankings_returns_empty_lists_without_flights(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 200

    assert response.json() == {
        "airports": [],
        "airlines": [],
        "routes": [],
    }


def test_aviation_rankings_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/aviation/rankings",
        headers=headers,
    )

    assert response.status_code == 200

    payload = response.json()

    assert len(payload["airports"]) == 3
    assert len(payload["routes"]) == 2
    assert payload["airlines"] == []


def test_aviation_rankings_normalizes_catalog_and_manual_airlines(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        airline = Airline(
            name="Ryanair",
            iata_code="FR",
            icao_code="RYR",
        )

        session.add(airline)
        session.flush()

        flown_flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(Flight.departure_on)
        ).all()

        assert len(flown_flights) == 3

        # Catalog airline.
        flown_flights[0].airline_id = airline.id

        # Same airline, manually entered with different casing and spaces.
        flown_flights[1].airline_name = "  RYANAIR  "

        # A distinct airline.
        flown_flights[2].airline_name = "easyJet"

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert planned_flight is not None

        # Planned flights must never contribute.
        planned_flight.airline_name = "TAP Air Portugal"

        session.commit()

    login_web(statistics_client)

    rankings_response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    overview_response = statistics_client.get("/api/v1/statistics/aviation/overview")

    highlights_response = statistics_client.get("/api/v1/statistics/highlights")

    assert rankings_response.status_code == 200
    assert overview_response.status_code == 200
    assert highlights_response.status_code == 200

    airlines = rankings_response.json()["airlines"]

    assert len(airlines) == 2

    assert airlines[0]["airline_name"].lower() == "ryanair"
    assert airlines[0]["flight_count"] == 2

    assert airlines[1]["airline_name"].lower() == "easyjet"
    assert airlines[1]["flight_count"] == 1

    # Overview must use the same airline normalization.
    assert overview_response.json()["airlines_flown"] == 2

    # Highlights must agree with the ranking.
    most_flown = highlights_response.json()["aviation"]["most_flown_airline"]

    assert most_flown is not None
    assert most_flown["airline_name"].lower() == "ryanair"
    assert most_flown["flight_count"] == 2


def test_aviation_rankings_supports_airports_without_codes_or_country(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        airport = Airport(
            id=101,
            ident="TEST-NO-COUNTRY",
            iata_code=None,
            icao_code=None,
            name="Airport Without Country",
            country_code=None,
            latitude=None,
            longitude=None,
            type="small_airport",
            scheduled_service=False,
        )

        session.add(airport)
        session.flush()

        session.add(
            Flight(
                user_id=user_id,
                departure_airport_id=1,
                arrival_airport_id=airport.id,
                departure_on=date(2025, 11, 1),
                status="flown",
            )
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 200

    payload = response.json()

    airport_ranking = next(item for item in payload["airports"] if item["airport_id"] == 101)

    assert airport_ranking == {
        "airport_id": 101,
        "airport_name": "Airport Without Country",
        "airport_code": "TEST-NO-COUNTRY",
        "country_code": None,
        "movement_count": 1,
    }

    route = next(item for item in payload["routes"] if item["second_airport"]["airport_id"] == 101)

    assert route["first_airport"]["airport_code"] == "LIS"

    assert route["second_airport"] == {
        "airport_id": 101,
        "airport_name": "Airport Without Country",
        "airport_code": "TEST-NO-COUNTRY",
        "country_code": None,
    }

    assert route["flight_count"] == 1


def test_aviation_rankings_limits_airports_and_routes_deterministically(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        for airport_id in range(101, 107):
            session.add(
                Airport(
                    id=airport_id,
                    ident=f"TEST-{airport_id}",
                    name=f"Test Airport {airport_id}",
                    country_code="PT",
                    latitude=None,
                    longitude=None,
                    type="small_airport",
                    scheduled_service=False,
                )
            )

        session.flush()

        for airport_id in range(101, 107):
            session.add(
                Flight(
                    user_id=user_id,
                    departure_airport_id=1,
                    arrival_airport_id=airport_id,
                    departure_on=date(2025, 11, 1),
                    status="flown",
                )
            )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 200

    payload = response.json()

    airports = payload["airports"]
    routes = payload["routes"]

    assert len(airports) == 5
    assert len(routes) == 5

    # Existing three movements + six additional departures.
    assert airports[0]["airport_id"] == 1
    assert airports[0]["movement_count"] == 9

    # Porto remains second.
    assert airports[1]["airport_id"] == 2
    assert airports[1]["movement_count"] == 2

    # All remaining airports have one movement.
    # Ties must be resolved by airport ID.
    assert [airport["airport_id"] for airport in airports] == [
        1,
        2,
        3,
        101,
        102,
    ]

    # LIS <-> OPO remains the most frequently used route.
    assert routes[0]["first_airport"]["airport_id"] == 1
    assert routes[0]["second_airport"]["airport_id"] == 2
    assert routes[0]["flight_count"] == 2

    # Remaining routes are tied at one flight.
    # Their order follows the normalized airport ID pairs.
    assert [
        (
            route["first_airport"]["airport_id"],
            route["second_airport"]["airport_id"],
        )
        for route in routes
    ] == [
        (1, 2),
        (1, 3),
        (1, 101),
        (1, 102),
        (1, 103),
    ]


def test_aviation_rankings_limits_airlines_and_orders_ties(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        airline_names = [
            "Airline F",
            "Airline C",
            "Airline A",
            "Airline E",
            "Airline B",
            "Airline D",
        ]

        for airline_name in airline_names:
            session.add(
                Flight(
                    user_id=user_id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2025, 11, 1),
                    airline_name=airline_name,
                    status="flown",
                )
            )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    assert response.status_code == 200

    airlines = response.json()["airlines"]

    assert len(airlines) == 5

    assert [airline["airline_name"] for airline in airlines] == [
        "Airline A",
        "Airline B",
        "Airline C",
        "Airline D",
        "Airline E",
    ]

    assert all(airline["flight_count"] == 1 for airline in airlines)


def test_aviation_rankings_excludes_unknown_airlines_without_excluding_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    rankings_response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    overview_response = statistics_client.get("/api/v1/statistics/overview")

    assert rankings_response.status_code == 200
    assert overview_response.status_code == 200

    rankings = rankings_response.json()
    summary = overview_response.json()["summary"]

    # Three completed flights exist.
    assert summary["flights"] == 3

    # Unknown airlines are not included in the airline ranking.
    assert rankings["airlines"] == []

    # Airports and routes still count those flights.
    assert len(rankings["airports"]) == 3
    assert len(rankings["routes"]) == 2


def test_distance_flight_records_select_earliest_date_on_ties(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        records = get_distance_flight_records(
            session=session,
            user_id=user_id,
        )

    assert records.longest is not None
    assert records.shortest is not None

    assert records.longest.departure_on == date(2025, 8, 1)
    assert records.shortest.departure_on == date(2025, 8, 1)

    assert records.longest.flight_id == records.shortest.flight_id

    assert records.longest.departure_airport_code == "LIS"
    assert records.longest.arrival_airport_code == "OPO"

    assert records.longest.distance_km == pytest.approx(
        277.8,
        abs=0.1,
    )


def test_distance_flight_records_without_flights(
    statistics_client: TestClient,
) -> None:
    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        records = get_distance_flight_records(
            session=session,
            user_id=user_id,
        )

    assert records.longest is None
    assert records.shortest is None


def test_distance_flight_records_are_user_isolated(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        first_user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        second_user_id = session.scalar(
            select(User.id).where(
                User.username == "anotheruser",
            )
        )

        assert first_user_id is not None
        assert second_user_id is not None

        first_records = get_distance_flight_records(
            session=session,
            user_id=first_user_id,
        )

        second_records = get_distance_flight_records(
            session=session,
            user_id=second_user_id,
        )

    assert first_records.longest is not None
    assert second_records.longest is not None

    # Different users have independent flight records.
    assert first_records.longest.flight_id != second_records.longest.flight_id


def test_highlights_longest_flight_matches_shared_distance_records(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        records = get_distance_flight_records(
            session=session,
            user_id=user_id,
        )

    assert records.longest is not None

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    highlight = response.json()["aviation"]["longest_flight"]

    assert highlight is not None

    assert highlight["flight_id"] == str(records.longest.flight_id)

    assert highlight["distance_km"] == round(
        records.longest.distance_km,
        1,
    )


def test_aviation_flight_records_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 401


def test_aviation_flight_records_without_flights(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    assert response.json() == {
        "longest_flight": None,
        "shortest_flight": None,
        "longest_flight_time": None,
        "shortest_flight_time": None,
    }


def test_aviation_flight_records_support_distance_without_duration(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    longest = payload["longest_flight"]
    shortest = payload["shortest_flight"]

    assert longest is not None
    assert shortest is not None

    # LIS <-> OPO has the same geographic distance in both directions.
    # The earlier departure wins the tie.
    assert longest["departure_on"] == "2025-08-01"
    assert shortest["departure_on"] == "2025-08-01"

    assert longest["flight_id"] == shortest["flight_id"]

    assert longest["departure_airport"] == {
        "airport_id": 1,
        "airport_name": "Lisbon Airport",
        "airport_code": "LIS",
        "country_code": "PT",
    }

    assert longest["arrival_airport"] == {
        "airport_id": 2,
        "airport_name": "Porto Airport",
        "airport_code": "OPO",
        "country_code": "PT",
    }

    assert longest["distance_km"] == 277.8

    assert payload["longest_flight_time"] is None
    assert payload["shortest_flight_time"] is None


def test_aviation_flight_records_select_duration_extremes(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(Flight.departure_on)
        ).all()

        assert len(flights) == 3

        # LIS -> OPO: 90 minutes.
        flights[0].departure_time = time(10, 0)
        flights[0].arrival_on = flights[0].departure_on
        flights[0].arrival_time = time(11, 30)

        # OPO -> LIS: 60 minutes.
        flights[1].departure_time = time(12, 0)
        flights[1].arrival_on = flights[1].departure_on
        flights[1].arrival_time = time(13, 0)

        # Missing destination timezone: duration unavailable.
        flights[2].departure_time = time(14, 0)
        flights[2].arrival_on = flights[2].departure_on
        flights[2].arrival_time = time(16, 0)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    longest_time = payload["longest_flight_time"]
    shortest_time = payload["shortest_flight_time"]

    assert longest_time is not None
    assert shortest_time is not None

    assert longest_time["duration_minutes"] == 90
    assert shortest_time["duration_minutes"] == 60

    assert longest_time["departure_on"] == "2025-08-01"
    assert shortest_time["departure_on"] == "2025-08-05"

    assert longest_time["departure_airport"]["airport_code"] == "LIS"
    assert longest_time["arrival_airport"]["airport_code"] == "OPO"

    assert shortest_time["departure_airport"]["airport_code"] == "OPO"
    assert shortest_time["arrival_airport"]["airport_code"] == "LIS"

    # Distance records remain available independently.
    assert payload["longest_flight"] is not None
    assert payload["shortest_flight"] is not None


def test_aviation_flight_records_respect_airport_timezones(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    session_override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(session_override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        destination = session.get(Airport, 3)

        assert lisbon is not None
        assert destination is not None

        lisbon.timezone_id = "Europe/Lisbon"
        destination.timezone_id = "Europe/Paris"

        flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
                Flight.departure_airport_id == 1,
                Flight.arrival_airport_id == 3,
            )
        )

        assert flight is not None

        flight.departure_time = time(10, 0)
        flight.arrival_on = flight.departure_on
        flight.arrival_time = time(13, 0)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    longest_time = payload["longest_flight_time"]
    shortest_time = payload["shortest_flight_time"]

    # This is the only flight with calculable duration.
    assert longest_time is not None
    assert shortest_time is not None

    assert longest_time["duration_minutes"] == 120
    assert shortest_time["duration_minutes"] == 120

    assert longest_time["flight_id"] == shortest_time["flight_id"]


def test_aviation_flight_records_are_user_isolated(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["longest_flight"] is not None
    assert payload["shortest_flight"] is not None

    # The second user's fixture flight has no complete schedule.
    assert payload["longest_flight_time"] is None
    assert payload["shortest_flight_time"] is None


def test_aviation_flight_records_match_longest_flight_highlight(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    records_response = statistics_client.get("/api/v1/statistics/aviation/records")

    highlights_response = statistics_client.get("/api/v1/statistics/highlights")

    assert records_response.status_code == 200
    assert highlights_response.status_code == 200

    record = records_response.json()["longest_flight"]

    highlight = highlights_response.json()["aviation"]["longest_flight"]

    assert record is not None
    assert highlight is not None

    assert record["flight_id"] == highlight["flight_id"]

    assert record["distance_km"] == highlight["distance_km"]

    assert record["departure_airport"]["airport_code"] == highlight["departure_airport_code"]

    assert record["arrival_airport"]["airport_code"] == highlight["arrival_airport_code"]


def test_aviation_flight_records_exclude_planned_flights_with_times(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        planned = session.scalar(
            select(Flight).where(
                Flight.status == "planned",
            )
        )

        assert planned is not None

        planned.departure_time = time(8, 0)
        planned.arrival_on = planned.departure_on
        planned.arrival_time = time(18, 0)

        # Capture the value before committing and closing the session.
        planned_departure_on = planned.departure_on.isoformat()

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["longest_flight"] is not None
    assert payload["shortest_flight"] is not None

    # Completed flights in the fixture have no recorded times.
    assert payload["longest_flight_time"] is None
    assert payload["shortest_flight_time"] is None

    assert payload["longest_flight"]["departure_on"] != planned_departure_on


def test_aviation_flight_records_duration_ties_use_earliest_date(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        for airport_id in (1, 2):
            airport = session.get(Airport, airport_id)

            assert airport is not None
            airport.timezone_id = "Europe/Lisbon"

        flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
                Flight.arrival_airport_id.in_([1, 2]),
            )
            .order_by(Flight.departure_on)
        ).all()

        assert len(flights) == 2

        for flight in flights:
            flight.departure_time = time(10, 0)
            flight.arrival_on = flight.departure_on
            flight.arrival_time = time(11, 30)

        earliest_id = str(flights[0].id)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    longest = payload["longest_flight_time"]
    shortest = payload["shortest_flight_time"]

    assert longest is not None
    assert shortest is not None

    assert longest["duration_minutes"] == 90
    assert shortest["duration_minutes"] == 90

    assert longest["flight_id"] == earliest_id
    assert shortest["flight_id"] == earliest_id


@pytest.mark.parametrize(
    ("departure_on", "departure_time", "arrival_time"),
    [
        (
            date(2025, 10, 26),
            time(1, 30),
            time(3, 30),
        ),
        (
            date(2025, 3, 30),
            time(1, 30),
            time(4, 0),
        ),
    ],
    ids=[
        "ambiguous_dst",
        "nonexistent_dst",
    ],
)
def test_aviation_flight_records_exclude_invalid_dst_times(
    statistics_client: TestClient,
    departure_on: date,
    departure_time: time,
    arrival_time: time,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(select(User.id).where(User.username == "goncalo"))

        assert user_id is not None

        lisbon = session.get(Airport, 1)
        porto = session.get(Airport, 2)

        assert lisbon is not None
        assert porto is not None

        lisbon.timezone_id = "Europe/Lisbon"
        porto.timezone_id = "Europe/Lisbon"

        flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
                Flight.departure_airport_id == 1,
                Flight.arrival_airport_id == 2,
            )
        )

        assert flight is not None

        flight.departure_on = departure_on
        flight.departure_time = departure_time

        flight.arrival_on = departure_on
        flight.arrival_time = arrival_time

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["longest_flight_time"] is None
    assert payload["shortest_flight_time"] is None

    # An invalid schedule must not invalidate geographic records.
    assert payload["longest_flight"] is not None
    assert payload["shortest_flight"] is not None


def test_aviation_activity_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert response.status_code == 401


def test_aviation_activity_without_flights(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert response.status_code == 200

    assert response.json() == {
        "years": [],
    }


def test_aviation_activity_aggregates_completed_flights_by_year(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert response.status_code == 200

    payload = response.json()

    assert len(payload["years"]) == 1

    year = payload["years"][0]

    assert year["year"] == 2025
    assert year["flights"] == 3
    assert year["flights_with_distance"] == 2

    single_distance = great_circle_distance_km(
        start_latitude=38.7742,
        start_longitude=-9.1342,
        end_latitude=41.2481,
        end_longitude=-8.6814,
    )

    assert year["distance_km"] == pytest.approx(
        round(single_distance * 2, 1),
    )


def test_aviation_activity_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(
        statistics_client,
        username="anotheruser",
    )

    response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert response.status_code == 200

    years = response.json()["years"]

    assert len(years) == 1

    assert years[0]["year"] == 2025
    assert years[0]["flights"] == 1
    assert years[0]["flights_with_distance"] == 1


def test_aviation_activity_orders_years_newest_first(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        session.add_all(
            [
                Flight(
                    user_id=user_id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2024, 6, 1),
                    status="flown",
                ),
                Flight(
                    user_id=user_id,
                    departure_airport_id=1,
                    arrival_airport_id=2,
                    departure_on=date(2026, 6, 1),
                    status="flown",
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert response.status_code == 200

    years = response.json()["years"]

    assert [item["year"] for item in years] == [
        2026,
        2025,
        2024,
    ]

    assert [item["flights"] for item in years] == [
        1,
        3,
        1,
    ]

    assert all(item["flights_with_distance"] <= item["flights"] for item in years)


def test_aviation_activity_matches_timeline_flight_counts(
    statistics_client: TestClient,
) -> None:
    """Annual completed-flight counts must share the same source."""

    seed_overview_records(statistics_client)

    login_web(statistics_client)

    timeline_response = statistics_client.get("/api/v1/statistics/timeline")

    aviation_response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert timeline_response.status_code == 200
    assert aviation_response.status_code == 200

    timeline_years = {item["year"]: item["flights"] for item in timeline_response.json()["years"]}

    aviation_years = {item["year"]: item["flights"] for item in aviation_response.json()["years"]}

    for year, flights in aviation_years.items():
        assert timeline_years[year] == flights

    # Years with travel activity but no completed flights
    # must remain valid in the general Timeline.
    for year, flights in timeline_years.items():
        if year not in aviation_years:
            assert flights == 0


def test_aviation_activity_matches_timeline_across_multiple_years(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        session.add(
            Flight(
                user_id=user_id,
                departure_airport_id=1,
                arrival_airport_id=2,
                departure_on=date(2026, 6, 10),
                status="flown",
            )
        )

        session.commit()

    login_web(statistics_client)

    timeline_response = statistics_client.get("/api/v1/statistics/timeline")

    aviation_response = statistics_client.get("/api/v1/statistics/aviation/activity")

    assert timeline_response.status_code == 200
    assert aviation_response.status_code == 200

    timeline_flights = {year["year"]: year["flights"] for year in timeline_response.json()["years"]}

    aviation_flights = {year["year"]: year["flights"] for year in aviation_response.json()["years"]}

    assert timeline_flights[2025] == 3
    assert timeline_flights[2026] == 1

    assert aviation_flights == {
        2026: 1,
        2025: 3,
    }

    assert {
        year: flights for year, flights in timeline_flights.items() if flights > 0
    } == aviation_flights


def test_trip_statistics_overview_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 401


def test_trip_statistics_overview_without_trips(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 200

    assert response.json() == {
        "total_trips": 0,
        "dated_trips": 0,
        "countries_across_trips": 0,
        "trips_with_flights": 0,
    }


def test_trip_statistics_overview_supports_mobile_authentication(
    statistics_client: TestClient,
) -> None:
    headers = login_mobile(statistics_client)

    response = statistics_client.get(
        "/api/v1/statistics/trips/overview",
        headers=headers,
    )

    assert response.status_code == 200

    assert response.json()["total_trips"] == 0


def test_trip_statistics_overview_counts_dated_trips(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        session.add_all(
            [
                Trip(
                    user_id=user_id,
                    name="Trip without dates",
                ),
                Trip(
                    user_id=user_id,
                    name="Trip with year precision",
                    started_on=date(2025, 1, 1),
                    started_on_precision="year",
                ),
                Trip(
                    user_id=user_id,
                    name="Trip with exact dates",
                    started_on=date(2026, 6, 10),
                    started_on_precision="day",
                    ended_on=date(2026, 6, 20),
                    ended_on_precision="day",
                ),
                Trip(
                    user_id=user_id,
                    name="Trip with end date only",
                    ended_on=date(2024, 9, 30),
                    ended_on_precision="day",
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 200

    assert response.json() == {
        "total_trips": 4,
        "dated_trips": 3,
        "countries_across_trips": 0,
        "trips_with_flights": 0,
    }


def test_trip_statistics_overview_deduplicates_countries(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Portugal Trip",
        )

        session.add(trip)
        session.flush()

        country_visits = session.scalars(
            select(CountryVisit)
            .where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
            .order_by(CountryVisit.started_on)
        ).all()

        assert len(country_visits) == 2

        city_visit = session.scalar(
            select(CityVisit)
            .join(
                City,
                City.id == CityVisit.city_id,
            )
            .where(
                CityVisit.user_id == user_id,
                City.country_code == "PT",
            )
        )

        assert city_visit is not None

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=country_visits[0].id,
                ),
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=country_visits[1].id,
                ),
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=city_visit.id,
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["countries_across_trips"] == 1


def test_trip_statistics_overview_counts_trips_with_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Trip with flights",
        )

        session.add(trip)
        session.flush()

        flown_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
        )

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert flown_flight is not None
        assert planned_flight is not None

        session.add_all(
            [
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flown_flight.id,
                ),
                TripFlight(
                    trip_id=trip.id,
                    flight_id=planned_flight.id,
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 200

    payload = response.json()

    assert payload["trips_with_flights"] == 1


def test_trip_statistics_overview_isolated_between_users(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        first_user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        second_user_id = session.scalar(
            select(User.id).where(
                User.username == "anotheruser",
            )
        )

        assert first_user_id is not None
        assert second_user_id is not None

        session.add_all(
            [
                Trip(
                    user_id=first_user_id,
                    name="First user's Trip",
                ),
                Trip(
                    user_id=second_user_id,
                    name="Second user's Trip 1",
                ),
                Trip(
                    user_id=second_user_id,
                    name="Second user's Trip 2",
                ),
            ]
        )

        session.commit()

    first_headers = login_mobile(
        statistics_client,
        username="goncalo",
    )

    second_headers = login_mobile(
        statistics_client,
        username="anotheruser",
    )

    first_response = statistics_client.get(
        "/api/v1/statistics/trips/overview",
        headers=first_headers,
    )

    second_response = statistics_client.get(
        "/api/v1/statistics/trips/overview",
        headers=second_headers,
    )

    assert first_response.status_code == 200
    assert second_response.status_code == 200

    first_payload = first_response.json()
    second_payload = second_response.json()

    assert first_payload == {
        "total_trips": 1,
        "dated_trips": 0,
        "countries_across_trips": 0,
        "trips_with_flights": 0,
    }

    assert second_payload == {
        "total_trips": 2,
        "dated_trips": 0,
        "countries_across_trips": 0,
        "trips_with_flights": 0,
    }


def test_trip_statistics_overview_excludes_unassociated_records(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 200

    payload = response.json()

    # The fixture contains visits and flights that have not
    # been associated with Trips.
    assert payload["countries_across_trips"] == 0
    assert payload["trips_with_flights"] == 0


def test_trip_statistics_overview_deduplicates_countries_across_trips(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trips = [
            Trip(
                user_id=user_id,
                name="Portugal 2024",
            ),
            Trip(
                user_id=user_id,
                name="Portugal 2025",
            ),
        ]

        session.add_all(trips)
        session.flush()

        country_visits = session.scalars(
            select(CountryVisit)
            .where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
            .order_by(CountryVisit.started_on)
        ).all()

        assert len(country_visits) == 2

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=trips[0].id,
                    country_visit_id=country_visits[0].id,
                ),
                TripCountryVisit(
                    trip_id=trips[1].id,
                    country_visit_id=country_visits[1].id,
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/overview")

    assert response.status_code == 200

    assert response.json() == {
        "total_trips": 4,
        "dated_trips": 0,
        "countries_across_trips": 1,
        "trips_with_flights": 0,
    }


def test_trip_statistics_overview_isolates_associated_records(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        first_user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        second_user_id = session.scalar(
            select(User.id).where(
                User.username == "anotheruser",
            )
        )

        assert first_user_id is not None
        assert second_user_id is not None

        first_trip = Trip(
            user_id=first_user_id,
            name="Portugal Trip",
        )

        second_trip = Trip(
            user_id=second_user_id,
            name="Brazil Trip",
        )

        session.add_all([first_trip, second_trip])
        session.flush()

        first_country_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == first_user_id,
                CountryVisit.country_code == "PT",
            )
        )

        second_country_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == second_user_id,
                CountryVisit.country_code == "BR",
            )
        )

        first_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == first_user_id,
                Flight.status == "flown",
            )
        )

        second_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == second_user_id,
                Flight.status == "flown",
            )
        )

        assert first_country_visit is not None
        assert second_country_visit is not None
        assert first_flight is not None
        assert second_flight is not None

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=first_trip.id,
                    country_visit_id=first_country_visit.id,
                ),
                TripCountryVisit(
                    trip_id=second_trip.id,
                    country_visit_id=second_country_visit.id,
                ),
                TripFlight(
                    trip_id=first_trip.id,
                    flight_id=first_flight.id,
                ),
                TripFlight(
                    trip_id=second_trip.id,
                    flight_id=second_flight.id,
                ),
            ]
        )

        session.commit()

    first_headers = login_mobile(
        statistics_client,
        username="goncalo",
    )

    second_headers = login_mobile(
        statistics_client,
        username="anotheruser",
    )

    first_response = statistics_client.get(
        "/api/v1/statistics/trips/overview",
        headers=first_headers,
    )

    second_response = statistics_client.get(
        "/api/v1/statistics/trips/overview",
        headers=second_headers,
    )

    assert first_response.status_code == 200
    assert second_response.status_code == 200

    assert first_response.json() == {
        "total_trips": 3,
        "dated_trips": 0,
        "countries_across_trips": 1,
        "trips_with_flights": 1,
    }

    assert second_response.json() == {
        "total_trips": 2,
        "dated_trips": 0,
        "countries_across_trips": 1,
        "trips_with_flights": 1,
    }


def test_trip_duration_records_select_longest_and_shortest(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trips = [
            Trip(
                user_id=user_id,
                name="Weekend",
                started_on=date(2025, 5, 10),
                started_on_precision="day",
                ended_on=date(2025, 5, 11),
                ended_on_precision="day",
            ),
            Trip(
                user_id=user_id,
                name="Summer Holiday",
                started_on=date(2025, 7, 1),
                started_on_precision="day",
                ended_on=date(2025, 7, 10),
                ended_on_precision="day",
            ),
            Trip(
                user_id=user_id,
                name="Day Trip",
                started_on=date(2025, 9, 1),
                started_on_precision="day",
                ended_on=date(2025, 9, 1),
                ended_on_precision="day",
            ),
        ]

        session.add_all(trips)
        session.flush()

        records = get_trip_duration_records(
            session=session,
            user_id=user_id,
        )

        assert records.longest is not None
        assert records.shortest is not None

        assert records.longest.trip_id == trips[1].id
        assert records.longest.trip_name == "Summer Holiday"
        assert records.longest.duration_days == 10
        assert records.longest.started_on == date(2025, 7, 1)
        assert records.longest.ended_on == date(2025, 7, 10)

        assert records.shortest.trip_id == trips[2].id
        assert records.shortest.trip_name == "Day Trip"
        assert records.shortest.duration_days == 1


def test_trip_duration_records_exclude_partial_dates(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        session.add_all(
            [
                Trip(
                    user_id=user_id,
                    name="Year Precision",
                    started_on=date(2024, 1, 1),
                    started_on_precision="year",
                    ended_on=date(2025, 1, 1),
                    ended_on_precision="year",
                ),
                Trip(
                    user_id=user_id,
                    name="Month Precision",
                    started_on=date(2025, 6, 1),
                    started_on_precision="month",
                    ended_on=date(2025, 7, 1),
                    ended_on_precision="month",
                ),
                Trip(
                    user_id=user_id,
                    name="Missing End",
                    started_on=date(2025, 8, 10),
                    started_on_precision="day",
                ),
                Trip(
                    user_id=user_id,
                    name="Missing Start",
                    ended_on=date(2025, 9, 10),
                    ended_on_precision="day",
                ),
            ]
        )

        session.flush()

        records = get_trip_duration_records(
            session=session,
            user_id=user_id,
        )

        assert records.longest is None
        assert records.shortest is None


def test_trip_duration_records_ties_prefer_earliest_start(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        later_trip = Trip(
            user_id=user_id,
            name="Later Trip",
            started_on=date(2025, 8, 10),
            started_on_precision="day",
            ended_on=date(2025, 8, 14),
            ended_on_precision="day",
        )

        earlier_trip = Trip(
            user_id=user_id,
            name="Earlier Trip",
            started_on=date(2025, 3, 1),
            started_on_precision="day",
            ended_on=date(2025, 3, 5),
            ended_on_precision="day",
        )

        session.add_all([later_trip, earlier_trip])
        session.flush()

        records = get_trip_duration_records(
            session=session,
            user_id=user_id,
        )

        assert records.longest is not None
        assert records.shortest is not None

        assert records.longest.trip_id == earlier_trip.id
        assert records.shortest.trip_id == earlier_trip.id

        assert records.longest.duration_days == 5
        assert records.shortest.duration_days == 5


def test_trip_duration_records_are_user_isolated(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        first_user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        second_user_id = session.scalar(
            select(User.id).where(
                User.username == "anotheruser",
            )
        )

        assert first_user_id is not None
        assert second_user_id is not None

        first_trip = Trip(
            user_id=first_user_id,
            name="Short Holiday",
            started_on=date(2025, 6, 1),
            started_on_precision="day",
            ended_on=date(2025, 6, 3),
            ended_on_precision="day",
        )

        second_trip = Trip(
            user_id=second_user_id,
            name="Very Long Holiday",
            started_on=date(2025, 1, 1),
            started_on_precision="day",
            ended_on=date(2025, 2, 15),
            ended_on_precision="day",
        )

        session.add_all([first_trip, second_trip])
        session.flush()

        first_records = get_trip_duration_records(
            session=session,
            user_id=first_user_id,
        )

        second_records = get_trip_duration_records(
            session=session,
            user_id=second_user_id,
        )

        assert first_records.longest is not None
        assert second_records.longest is not None

        assert first_records.longest.trip_id == first_trip.id
        assert first_records.shortest is not None
        assert first_records.shortest.trip_id == first_trip.id

        assert second_records.longest.trip_id == second_trip.id
        assert second_records.shortest is not None
        assert second_records.shortest.trip_id == second_trip.id


def test_trip_highlights_longest_matches_shared_duration_records(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Known Duration Trip",
            started_on=date(2025, 4, 10),
            started_on_precision="day",
            ended_on=date(2025, 4, 20),
            ended_on_precision="day",
        )

        session.add(trip)
        session.flush()

        records = get_trip_duration_records(
            session=session,
            user_id=user_id,
        )

        assert records.longest is not None

        expected_id = str(records.longest.trip_id)
        expected_name = records.longest.trip_name
        expected_duration = records.longest.duration_days

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/highlights")

    assert response.status_code == 200

    assert response.json()["trips"]["longest_trip"] == {
        "trip_id": expected_id,
        "trip_name": expected_name,
        "duration_days": expected_duration,
    }


def test_trip_association_records_without_associations(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        # The fixture contains Trips, visits and flights,
        # but no associations between them.
        most_countries = get_most_countries_trip(
            session=session,
            user_id=user_id,
        )

        most_flights = get_most_flown_flights_trip(
            session=session,
            user_id=user_id,
        )

        assert most_countries is None
        assert most_flights is None


def test_trip_association_records_count_distinct_countries(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Portugal and Spain",
        )

        session.add(trip)
        session.flush()

        portugal_visits = session.scalars(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
        ).all()

        spain_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "ES",
            )
        )

        lisbon_visits = session.scalars(
            select(CityVisit).where(
                CityVisit.user_id == user_id,
                CityVisit.city_id == 2267057,
            )
        ).all()

        assert len(portugal_visits) == 2
        assert spain_visit is not None
        assert len(lisbon_visits) == 2

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=visit.id,
                )
                for visit in portugal_visits
            ]
            + [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=spain_visit.id,
                )
            ]
            + [
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=visit.id,
                )
                for visit in lisbon_visits
            ]
        )

        session.flush()

        record = get_most_countries_trip(
            session=session,
            user_id=user_id,
        )

        assert record is not None

        assert record.trip_id == trip.id
        assert record.trip_name == "Portugal and Spain"
        assert record.count == 2


def test_trip_association_records_infer_country_from_associated_city_visit(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Lisbon Visit",
        )

        session.add(trip)
        session.flush()

        city_visit = session.scalar(
            select(CityVisit).where(
                CityVisit.user_id == user_id,
                CityVisit.city_id == 2267057,
            )
        )

        assert city_visit is not None

        session.add(
            TripCityVisit(
                trip_id=trip.id,
                city_visit_id=city_visit.id,
            )
        )

        session.flush()

        record = get_most_countries_trip(
            session=session,
            user_id=user_id,
        )

        assert record is not None
        assert record.trip_id == trip.id
        assert record.count == 1


def test_trip_association_records_count_only_flown_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Flight Collection",
        )

        session.add(trip)
        session.flush()

        flown_flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(
                Flight.departure_on,
                Flight.id,
            )
        ).all()

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert len(flown_flights) == 3
        assert planned_flight is not None

        session.add_all(
            [
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flown_flights[0].id,
                ),
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flown_flights[1].id,
                ),
                TripFlight(
                    trip_id=trip.id,
                    flight_id=planned_flight.id,
                ),
            ]
        )

        session.flush()

        record = get_most_flown_flights_trip(
            session=session,
            user_id=user_id,
        )

        assert record is not None
        assert record.trip_id == trip.id
        assert record.count == 2


def test_trip_association_records_exclude_planned_only_trips(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Future Journey",
        )

        session.add(trip)
        session.flush()

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert planned_flight is not None

        session.add(
            TripFlight(
                trip_id=trip.id,
                flight_id=planned_flight.id,
            )
        )

        session.flush()

        record = get_most_flown_flights_trip(
            session=session,
            user_id=user_id,
        )

        assert record is None


def test_trip_association_records_ties_prefer_earliest_start(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        earlier_trip = Trip(
            user_id=user_id,
            name="Earlier Trip",
            started_on=date(2024, 6, 1),
            started_on_precision="day",
        )

        later_trip = Trip(
            user_id=user_id,
            name="Later Trip",
            started_on=date(2025, 6, 1),
            started_on_precision="day",
        )

        session.add_all([later_trip, earlier_trip])
        session.flush()

        portugal_visits = session.scalars(
            select(CountryVisit)
            .where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
            .order_by(CountryVisit.started_on)
        ).all()

        assert len(portugal_visits) == 2

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=earlier_trip.id,
                    country_visit_id=portugal_visits[0].id,
                ),
                TripCountryVisit(
                    trip_id=later_trip.id,
                    country_visit_id=portugal_visits[1].id,
                ),
            ]
        )

        session.flush()

        record = get_most_countries_trip(
            session=session,
            user_id=user_id,
        )

        assert record is not None
        assert record.trip_id == earlier_trip.id
        assert record.count == 1


def test_trip_association_country_records_are_user_isolated(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        first_user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        second_user_id = session.scalar(
            select(User.id).where(
                User.username == "anotheruser",
            )
        )

        assert first_user_id is not None
        assert second_user_id is not None

        first_trip = Trip(
            user_id=first_user_id,
            name="Portugal Trip",
        )

        second_trip = Trip(
            user_id=second_user_id,
            name="Brazil Trip",
        )

        session.add_all([first_trip, second_trip])
        session.flush()

        portugal_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == first_user_id,
                CountryVisit.country_code == "PT",
            )
        )

        brazil_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == second_user_id,
                CountryVisit.country_code == "BR",
            )
        )

        assert portugal_visit is not None
        assert brazil_visit is not None

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=first_trip.id,
                    country_visit_id=portugal_visit.id,
                ),
                TripCountryVisit(
                    trip_id=second_trip.id,
                    country_visit_id=brazil_visit.id,
                ),
            ]
        )

        session.flush()

        first_record = get_most_countries_trip(
            session=session,
            user_id=first_user_id,
        )

        second_record = get_most_countries_trip(
            session=session,
            user_id=second_user_id,
        )

        assert first_record is not None
        assert second_record is not None

        assert first_record.trip_id == first_trip.id
        assert second_record.trip_id == second_trip.id

        assert first_record.count == 1
        assert second_record.count == 1


def test_trip_records_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 401


def test_trip_records_without_trips(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 200

    assert response.json() == {
        "longest_trip": None,
        "shortest_trip": None,
        "most_countries_trip": None,
        "most_flown_flights_trip": None,
    }


def test_trip_records_select_duration_extremes(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        short_trip = Trip(
            user_id=user_id,
            name="Weekend in Porto",
            started_on=date(2025, 5, 10),
            started_on_precision="day",
            ended_on=date(2025, 5, 11),
            ended_on_precision="day",
        )

        long_trip = Trip(
            user_id=user_id,
            name="Japan Adventure",
            started_on=date(2025, 10, 4),
            started_on_precision="day",
            ended_on=date(2025, 10, 24),
            ended_on_precision="day",
        )

        partial_trip = Trip(
            user_id=user_id,
            name="Approximate Trip",
            started_on=date(2024, 1, 1),
            started_on_precision="year",
            ended_on=date(2025, 1, 1),
            ended_on_precision="year",
        )

        session.add_all(
            [
                short_trip,
                long_trip,
                partial_trip,
            ]
        )

        session.flush()

        short_id = str(short_trip.id)
        long_id = str(long_trip.id)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["longest_trip"] == {
        "trip_id": long_id,
        "trip_name": "Japan Adventure",
        "started_on": "2025-10-04",
        "ended_on": "2025-10-24",
        "duration_days": 21,
    }

    assert payload["shortest_trip"] == {
        "trip_id": short_id,
        "trip_name": "Weekend in Porto",
        "started_on": "2025-05-10",
        "ended_on": "2025-05-11",
        "duration_days": 2,
    }

    assert payload["most_countries_trip"] is None
    assert payload["most_flown_flights_trip"] is None


def test_trip_records_select_country_and_flight_records(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        country_trip = Trip(
            user_id=user_id,
            name="Portugal and Spain",
        )

        flight_trip = Trip(
            user_id=user_id,
            name="Flight Collection",
        )

        session.add_all(
            [
                country_trip,
                flight_trip,
            ]
        )

        session.flush()

        portugal_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
        )

        spain_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "ES",
            )
        )

        lisbon_visit = session.scalar(
            select(CityVisit).where(
                CityVisit.user_id == user_id,
                CityVisit.city_id == 2267057,
            )
        )

        assert portugal_visit is not None
        assert spain_visit is not None
        assert lisbon_visit is not None

        flown_flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(
                Flight.departure_on,
                Flight.id,
            )
        ).all()

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert len(flown_flights) == 3
        assert planned_flight is not None

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=country_trip.id,
                    country_visit_id=portugal_visit.id,
                ),
                TripCountryVisit(
                    trip_id=country_trip.id,
                    country_visit_id=spain_visit.id,
                ),
                TripCityVisit(
                    trip_id=country_trip.id,
                    city_visit_id=lisbon_visit.id,
                ),
                TripFlight(
                    trip_id=flight_trip.id,
                    flight_id=flown_flights[0].id,
                ),
                TripFlight(
                    trip_id=flight_trip.id,
                    flight_id=flown_flights[1].id,
                ),
                TripFlight(
                    trip_id=flight_trip.id,
                    flight_id=planned_flight.id,
                ),
            ]
        )

        country_trip_id = str(country_trip.id)
        flight_trip_id = str(flight_trip.id)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["most_countries_trip"] == {
        "trip_id": country_trip_id,
        "trip_name": "Portugal and Spain",
        "started_on": None,
        "started_on_precision": None,
        "country_count": 2,
    }

    assert payload["most_flown_flights_trip"] == {
        "trip_id": flight_trip_id,
        "trip_name": "Flight Collection",
        "started_on": None,
        "started_on_precision": None,
        "flight_count": 2,
    }


def test_trip_records_exclude_planned_only_flights(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Future Journey",
        )

        session.add(trip)
        session.flush()

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert planned_flight is not None

        session.add(
            TripFlight(
                trip_id=trip.id,
                flight_id=planned_flight.id,
            )
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["most_flown_flights_trip"] is None


def test_trip_records_are_user_isolated(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        first_user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        second_user_id = session.scalar(
            select(User.id).where(
                User.username == "anotheruser",
            )
        )

        assert first_user_id is not None
        assert second_user_id is not None

        first_trip = Trip(
            user_id=first_user_id,
            name="First User Trip",
            started_on=date(2025, 6, 1),
            started_on_precision="day",
            ended_on=date(2025, 6, 3),
            ended_on_precision="day",
        )

        second_trip = Trip(
            user_id=second_user_id,
            name="Second User Trip",
            started_on=date(2025, 1, 1),
            started_on_precision="day",
            ended_on=date(2025, 2, 15),
            ended_on_precision="day",
        )

        session.add_all([first_trip, second_trip])
        session.flush()

        first_id = str(first_trip.id)
        second_id = str(second_trip.id)

        session.commit()

    first_headers = login_mobile(
        statistics_client,
        username="goncalo",
    )

    second_headers = login_mobile(
        statistics_client,
        username="anotheruser",
    )

    first_response = statistics_client.get(
        "/api/v1/statistics/trips/records",
        headers=first_headers,
    )

    second_response = statistics_client.get(
        "/api/v1/statistics/trips/records",
        headers=second_headers,
    )

    assert first_response.status_code == 200
    assert second_response.status_code == 200

    first_payload = first_response.json()
    second_payload = second_response.json()

    assert first_payload["longest_trip"]["trip_id"] == first_id
    assert first_payload["shortest_trip"]["trip_id"] == first_id

    assert second_payload["longest_trip"]["trip_id"] == second_id
    assert second_payload["shortest_trip"]["trip_id"] == second_id

    assert first_payload["most_countries_trip"] is None
    assert first_payload["most_flown_flights_trip"] is None

    assert second_payload["most_countries_trip"] is None
    assert second_payload["most_flown_flights_trip"] is None


def test_trip_records_longest_matches_highlights(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        session.add_all(
            [
                Trip(
                    user_id=user_id,
                    name="Short Trip",
                    started_on=date(2025, 5, 10),
                    started_on_precision="day",
                    ended_on=date(2025, 5, 11),
                    ended_on_precision="day",
                ),
                Trip(
                    user_id=user_id,
                    name="Long Trip",
                    started_on=date(2025, 7, 1),
                    started_on_precision="day",
                    ended_on=date(2025, 7, 15),
                    ended_on_precision="day",
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    records_response = statistics_client.get("/api/v1/statistics/trips/records")

    highlights_response = statistics_client.get("/api/v1/statistics/highlights")

    assert records_response.status_code == 200
    assert highlights_response.status_code == 200

    longest_record = records_response.json()["longest_trip"]

    longest_highlight = highlights_response.json()["trips"]["longest_trip"]

    assert longest_record is not None
    assert longest_highlight is not None

    assert longest_record["trip_id"] == longest_highlight["trip_id"]

    assert longest_record["trip_name"] == longest_highlight["trip_name"]

    assert longest_record["duration_days"] == longest_highlight["duration_days"]


def test_trip_records_association_ties_use_trip_uuid(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        first_trip = Trip(
            user_id=user_id,
            name="First Trip",
        )

        second_trip = Trip(
            user_id=user_id,
            name="Second Trip",
        )

        session.add_all([first_trip, second_trip])
        session.flush()

        trip_ids = [
            first_trip.id,
            second_trip.id,
        ]

        expected_winner = str(min(trip_ids, key=str))

        portugal_visits = session.scalars(
            select(CountryVisit)
            .where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
            .order_by(CountryVisit.started_on)
        ).all()

        assert len(portugal_visits) == 2

        flown_flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(
                Flight.departure_on,
                Flight.id,
            )
        ).all()

        assert len(flown_flights) == 3

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=first_trip.id,
                    country_visit_id=portugal_visits[0].id,
                ),
                TripCountryVisit(
                    trip_id=second_trip.id,
                    country_visit_id=portugal_visits[1].id,
                ),
                TripFlight(
                    trip_id=first_trip.id,
                    flight_id=flown_flights[0].id,
                ),
                TripFlight(
                    trip_id=second_trip.id,
                    flight_id=flown_flights[1].id,
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 200

    payload = response.json()

    countries_record = payload["most_countries_trip"]
    flights_record = payload["most_flown_flights_trip"]

    assert countries_record is not None
    assert flights_record is not None

    assert countries_record["country_count"] == 1
    assert flights_record["flight_count"] == 1

    assert countries_record["trip_id"] == expected_winner
    assert flights_record["trip_id"] == expected_winner


def test_trip_records_preserve_partial_start_dates(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        country_trip = Trip(
            user_id=user_id,
            name="Year Precision Trip",
            started_on=date(2024, 1, 1),
            started_on_precision="year",
        )

        flight_trip = Trip(
            user_id=user_id,
            name="Month Precision Trip",
            started_on=date(2025, 6, 1),
            started_on_precision="month",
        )

        session.add_all([country_trip, flight_trip])
        session.flush()

        portugal_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
        )

        flown_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
        )

        assert portugal_visit is not None
        assert flown_flight is not None

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=country_trip.id,
                    country_visit_id=portugal_visit.id,
                ),
                TripFlight(
                    trip_id=flight_trip.id,
                    flight_id=flown_flight.id,
                ),
            ]
        )

        country_trip_id = str(country_trip.id)
        flight_trip_id = str(flight_trip.id)

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/records")

    assert response.status_code == 200

    payload = response.json()

    assert payload["most_countries_trip"] == {
        "trip_id": country_trip_id,
        "trip_name": "Year Precision Trip",
        "started_on": "2024-01-01",
        "started_on_precision": "year",
        "country_count": 1,
    }

    assert payload["most_flown_flights_trip"] == {
        "trip_id": flight_trip_id,
        "trip_name": "Month Precision Trip",
        "started_on": "2025-06-01",
        "started_on_precision": "month",
        "flight_count": 1,
    }

    assert payload["longest_trip"] is None
    assert payload["shortest_trip"] is None


def test_trip_insights_shared_country_aggregation(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        first_trip = Trip(
            user_id=user_id,
            name="Portugal Trip",
        )

        second_trip = Trip(
            user_id=user_id,
            name="Spain Trip",
        )

        session.add_all([first_trip, second_trip])
        session.flush()

        portugal_visits = session.scalars(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
        ).all()

        spain_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "ES",
            )
        )

        lisbon_visit = session.scalar(
            select(CityVisit).where(
                CityVisit.user_id == user_id,
                CityVisit.city_id == 2267057,
            )
        )

        assert len(portugal_visits) == 2
        assert spain_visit is not None
        assert lisbon_visit is not None

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=first_trip.id,
                    country_visit_id=portugal_visits[0].id,
                ),
                TripCountryVisit(
                    trip_id=first_trip.id,
                    country_visit_id=portugal_visits[1].id,
                ),
                TripCityVisit(
                    trip_id=first_trip.id,
                    city_visit_id=lisbon_visit.id,
                ),
                TripCountryVisit(
                    trip_id=second_trip.id,
                    country_visit_id=spain_visit.id,
                ),
            ]
        )

        session.flush()

        result = get_trip_country_codes_by_trip(
            session=session,
            user_id=user_id,
        )

        assert result[first_trip.id] == {"PT"}
        assert result[second_trip.id] == {"ES"}


def test_trip_insights_shared_flight_aggregation(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Flight Trip",
        )

        session.add(trip)
        session.flush()

        flown_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
        )

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert flown_flight is not None
        assert planned_flight is not None

        session.add_all(
            [
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flown_flight.id,
                ),
                TripFlight(
                    trip_id=trip.id,
                    flight_id=planned_flight.id,
                ),
            ]
        )

        session.flush()

        all_flights = get_trip_flight_ids_by_trip(
            session=session,
            user_id=user_id,
        )

        completed_flights = get_trip_flight_ids_by_trip(
            session=session,
            user_id=user_id,
            flown_only=True,
        )

        assert all_flights[trip.id] == {
            flown_flight.id,
            planned_flight.id,
        }

        assert completed_flights[trip.id] == {
            flown_flight.id,
        }


def test_trip_insights_requires_authentication(
    statistics_client: TestClient,
) -> None:
    response = statistics_client.get("/api/v1/statistics/trips/insights")

    assert response.status_code == 401


def test_trip_insights_without_trips(
    statistics_client: TestClient,
) -> None:
    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/insights")

    assert response.status_code == 200

    assert response.json() == {
        "average_countries_per_trip": 0.0,
        "average_flights_per_trip": 0.0,
        "trips_without_dates": 0,
        "trips_with_completed_flights": 0,
    }


def test_trip_insights_count_only_completely_undated_trips(
    statistics_client: TestClient,
) -> None:
    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        session.add_all(
            [
                Trip(
                    user_id=user_id,
                    name="No Dates",
                ),
                Trip(
                    user_id=user_id,
                    name="Start Only",
                    started_on=date(2025, 5, 10),
                    started_on_precision="day",
                ),
                Trip(
                    user_id=user_id,
                    name="End Only",
                    ended_on=date(2025, 5, 15),
                    ended_on_precision="day",
                ),
                Trip(
                    user_id=user_id,
                    name="Complete Dates",
                    started_on=date(2025, 6, 1),
                    started_on_precision="day",
                    ended_on=date(2025, 6, 10),
                    ended_on_precision="day",
                ),
            ]
        )

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/insights")

    assert response.status_code == 200

    assert response.json() == {
        "average_countries_per_trip": 0.0,
        "average_flights_per_trip": 0.0,
        "trips_without_dates": 1,
        "trips_with_completed_flights": 0,
    }


def test_trip_insights_calculate_association_averages(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip_ids = session.scalars(
            select(Trip.id)
            .where(
                Trip.user_id == user_id,
            )
            .order_by(Trip.id)
        ).all()

        assert len(trip_ids) >= 2

        first_trip_id = trip_ids[0]
        second_trip_id = trip_ids[1]

        portugal_visits = session.scalars(
            select(CountryVisit)
            .where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "PT",
            )
            .order_by(CountryVisit.id)
        ).all()

        spain_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == user_id,
                CountryVisit.country_code == "ES",
            )
        )

        lisbon_visit = session.scalar(
            select(CityVisit).where(
                CityVisit.user_id == user_id,
                CityVisit.city_id == 2267057,
            )
        )

        flown_flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(Flight.id)
        ).all()

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert len(portugal_visits) == 2
        assert spain_visit is not None
        assert lisbon_visit is not None

        assert len(flown_flights) >= 2
        assert planned_flight is not None

        session.add_all(
            [
                # First Trip: Portugal + Spain.
                TripCountryVisit(
                    trip_id=first_trip_id,
                    country_visit_id=portugal_visits[0].id,
                ),
                TripCountryVisit(
                    trip_id=first_trip_id,
                    country_visit_id=spain_visit.id,
                ),
                TripCityVisit(
                    trip_id=first_trip_id,
                    city_visit_id=lisbon_visit.id,
                ),
                # Second Trip: Portugal.
                TripCountryVisit(
                    trip_id=second_trip_id,
                    country_visit_id=portugal_visits[1].id,
                ),
                # First Trip: one completed + one planned flight.
                TripFlight(
                    trip_id=first_trip_id,
                    flight_id=flown_flights[0].id,
                ),
                TripFlight(
                    trip_id=first_trip_id,
                    flight_id=planned_flight.id,
                ),
                # Second Trip: one completed flight.
                TripFlight(
                    trip_id=second_trip_id,
                    flight_id=flown_flights[1].id,
                ),
            ]
        )

        session.commit()

        total_trips = len(trip_ids)

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/insights")

    assert response.status_code == 200

    payload = response.json()

    # Three country contributions across two Trips:
    # First Trip: PT + ES = 2.
    # Second Trip: PT = 1.
    expected_country_average = round(3 / total_trips, 2)

    # Three flight associations:
    # Two flown, one planned.
    expected_flight_average = round(3 / total_trips, 2)

    assert payload["average_countries_per_trip"] == (expected_country_average)

    assert payload["average_flights_per_trip"] == (expected_flight_average)

    assert payload["trips_with_completed_flights"] == 2


def test_trip_insights_average_uses_half_up_rounding() -> None:
    assert _average(total=0, count=0) == 0.0

    assert _average(total=5, count=2) == 2.5

    assert _average(total=1, count=3) == 0.33

    assert _average(total=2, count=3) == 0.67

    # 1 / 8 = 0.125.
    # ROUND_HALF_UP rounds this to 0.13.
    assert _average(total=1, count=8) == 0.13


def test_trip_insights_planned_flights_affect_average_only(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        trip = Trip(
            user_id=user_id,
            name="Future Flight Trip",
        )

        session.add(trip)
        session.flush()

        trip_id = trip.id

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == user_id,
                Flight.status == "planned",
            )
        )

        assert planned_flight is not None

        session.add(
            TripFlight(
                trip_id=trip_id,
                flight_id=planned_flight.id,
            )
        )

        total_trips = session.scalar(
            select(func.count(Trip.id)).where(
                Trip.user_id == user_id,
            )
        )

        assert total_trips is not None

        session.commit()

    login_web(statistics_client)

    response = statistics_client.get("/api/v1/statistics/trips/insights")

    assert response.status_code == 200

    payload = response.json()

    assert payload["average_flights_per_trip"] == round(
        1 / total_trips,
        2,
    )

    assert payload["trips_with_completed_flights"] == 0


def test_trip_insights_undated_count_matches_overview(
    statistics_client: TestClient,
) -> None:
    seed_overview_records(statistics_client)

    login_web(statistics_client)

    overview_response = statistics_client.get("/api/v1/statistics/trips/overview")

    insights_response = statistics_client.get("/api/v1/statistics/trips/insights")

    assert overview_response.status_code == 200
    assert insights_response.status_code == 200

    overview = overview_response.json()
    insights = insights_response.json()

    expected_undated = overview["total_trips"] - overview["dated_trips"]

    assert insights["trips_without_dates"] == expected_undated


def test_trip_insights_are_user_isolated(
    statistics_client: TestClient,
) -> None:
    """Only owned Trips and explicitly associated records contribute."""

    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        first_user = session.scalar(
            select(User).where(
                User.username == "goncalo",
            )
        )

        second_user = session.scalar(
            select(User).where(
                User.username == "anotheruser",
            )
        )

        assert first_user is not None
        assert second_user is not None

        # -----------------------------------------------------
        # 1. Existing Trips
        # -----------------------------------------------------

        first_trip = session.scalar(
            select(Trip).where(
                Trip.user_id == first_user.id,
                Trip.name == "Portugal Trip",
            )
        )

        first_user_undated_trip = session.scalar(
            select(Trip).where(
                Trip.user_id == first_user.id,
                Trip.name == "Another Trip",
            )
        )

        second_trip = session.scalar(
            select(Trip).where(
                Trip.user_id == second_user.id,
                Trip.name == "Other User Trip",
            )
        )

        assert first_trip is not None
        assert first_user_undated_trip is not None
        assert second_trip is not None

        # First user: one dated Trip, one undated Trip.
        first_trip.started_on = date(2025, 6, 1)
        first_trip.started_on_precision = "day"

        assert first_user_undated_trip.started_on is None
        assert first_user_undated_trip.ended_on is None

        # Second user: one dated Trip.
        second_trip.started_on = date(2025, 7, 1)
        second_trip.started_on_precision = "day"

        second_trip.ended_on = date(2025, 7, 10)
        second_trip.ended_on_precision = "day"

        # -----------------------------------------------------
        # 2. Country and City Visits
        # -----------------------------------------------------

        portugal_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == first_user.id,
                CountryVisit.country_code == "PT",
            )
        )

        lisbon_visit = session.scalar(
            select(CityVisit).where(
                CityVisit.user_id == first_user.id,
                CityVisit.city_id == 2267057,
            )
        )

        brazil_visit = session.scalar(
            select(CountryVisit).where(
                CountryVisit.user_id == second_user.id,
                CountryVisit.country_code == "BR",
            )
        )

        assert portugal_visit is not None
        assert lisbon_visit is not None
        assert brazil_visit is not None

        # -----------------------------------------------------
        # 3. Flights
        # -----------------------------------------------------

        planned_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == first_user.id,
                Flight.status == "planned",
            )
        )

        completed_flight = session.scalar(
            select(Flight).where(
                Flight.user_id == second_user.id,
                Flight.status == "flown",
            )
        )

        assert planned_flight is not None
        assert completed_flight is not None

        # -----------------------------------------------------
        # 4. Explicit Trip Associations
        # -----------------------------------------------------

        session.add_all(
            [
                # First user:
                #
                # Portugal through both a Country Visit
                # and a City Visit.
                #
                # Must count as ONE distinct country.
                TripCountryVisit(
                    trip_id=first_trip.id,
                    country_visit_id=portugal_visit.id,
                ),
                TripCityVisit(
                    trip_id=first_trip.id,
                    city_visit_id=lisbon_visit.id,
                ),
                # Planned flight contributes to average
                # flights, but not completed-flight Trips.
                TripFlight(
                    trip_id=first_trip.id,
                    flight_id=planned_flight.id,
                ),
                # Second user:
                #
                # Brazil and one completed flight.
                TripCountryVisit(
                    trip_id=second_trip.id,
                    country_visit_id=brazil_visit.id,
                ),
                TripFlight(
                    trip_id=second_trip.id,
                    flight_id=completed_flight.id,
                ),
            ]
        )

        session.commit()

    # ---------------------------------------------------------
    # 5. Authenticate users independently
    # ---------------------------------------------------------

    first_headers = login_mobile(
        statistics_client,
        username="goncalo",
    )

    second_headers = login_mobile(
        statistics_client,
        username="anotheruser",
    )

    # ---------------------------------------------------------
    # 6. Request personal Trip Insights
    # ---------------------------------------------------------

    first_response = statistics_client.get(
        "/api/v1/statistics/trips/insights",
        headers=first_headers,
    )

    second_response = statistics_client.get(
        "/api/v1/statistics/trips/insights",
        headers=second_headers,
    )

    assert first_response.status_code == 200
    assert second_response.status_code == 200

    # ---------------------------------------------------------
    # 7. Verify exact isolated responses
    # ---------------------------------------------------------

    assert first_response.json() == {
        "average_countries_per_trip": 0.5,
        "average_flights_per_trip": 0.5,
        "trips_without_dates": 1,
        "trips_with_completed_flights": 0,
    }

    assert second_response.json() == {
        "average_countries_per_trip": 1.0,
        "average_flights_per_trip": 1.0,
        "trips_without_dates": 0,
        "trips_with_completed_flights": 1,
    }


def test_geography_rankings_match_highlights(
    statistics_client: TestClient,
) -> None:
    """Geography highlights must match the leading ranking entries."""

    seed_overview_records(statistics_client)

    login_web(statistics_client)

    rankings_response = statistics_client.get("/api/v1/statistics/geography/rankings")

    highlights_response = statistics_client.get("/api/v1/statistics/highlights")

    assert rankings_response.status_code == 200
    assert highlights_response.status_code == 200

    rankings = rankings_response.json()
    highlights = highlights_response.json()["geography"]

    assert rankings["countries"]
    assert rankings["cities"]

    top_country = rankings["countries"][0]
    most_visited_country = highlights["most_visited_country"]

    assert most_visited_country is not None

    assert most_visited_country == {
        "country_code": top_country["country_code"],
        "country_name": top_country["country_name"],
        "visit_count": top_country["visit_count"],
    }

    top_city = rankings["cities"][0]
    most_visited_city = highlights["most_visited_city"]

    assert most_visited_city is not None

    assert most_visited_city == {
        "city_id": top_city["city_id"],
        "city_name": top_city["city_name"],
        "country_code": top_city["country_code"],
        "visit_count": top_city["visit_count"],
    }


def test_aviation_rankings_match_highlights(
    statistics_client: TestClient,
) -> None:
    """Aviation highlights must match the leading ranking entries."""

    seed_overview_records(statistics_client)

    override = statistics_client.app.dependency_overrides[get_db]

    with contextmanager(override)() as session:
        user_id = session.scalar(
            select(User.id).where(
                User.username == "goncalo",
            )
        )

        assert user_id is not None

        flights = session.scalars(
            select(Flight)
            .where(
                Flight.user_id == user_id,
                Flight.status == "flown",
            )
            .order_by(Flight.id)
        ).all()

        assert len(flights) >= 3

        flights[0].airline_name = "Ryanair"
        flights[1].airline_name = "RYANAIR"

        # The third flight intentionally has no airline.
        assert flights[2].airline_id is None
        assert flights[2].airline_name is None

        session.commit()

    login_web(statistics_client)

    rankings_response = statistics_client.get("/api/v1/statistics/aviation/rankings")

    highlights_response = statistics_client.get("/api/v1/statistics/highlights")

    assert rankings_response.status_code == 200
    assert highlights_response.status_code == 200

    rankings = rankings_response.json()
    highlights = highlights_response.json()["aviation"]

    # ---------------------------------------------------------
    # Airport consistency
    # ---------------------------------------------------------

    assert rankings["airports"]

    top_airport = rankings["airports"][0]
    most_used_airport = highlights["most_used_airport"]

    assert most_used_airport is not None

    assert most_used_airport["airport_id"] == top_airport["airport_id"]
    assert most_used_airport["airport_name"] == top_airport["airport_name"]
    assert most_used_airport["country_code"] == top_airport["country_code"]
    assert most_used_airport["movement_count"] == top_airport["movement_count"]

    # ---------------------------------------------------------
    # Airline consistency
    # ---------------------------------------------------------

    assert rankings["airlines"]

    top_airline = rankings["airlines"][0]
    most_flown_airline = highlights["most_flown_airline"]

    assert most_flown_airline is not None

    assert most_flown_airline == {
        "airline_name": top_airline["airline_name"],
        "flight_count": top_airline["flight_count"],
    }

    assert most_flown_airline["airline_name"].casefold() == "ryanair"
    assert most_flown_airline["flight_count"] == 2
