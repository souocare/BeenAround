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
