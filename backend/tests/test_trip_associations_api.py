"""Integration tests for Trip visit association endpoints."""

from collections.abc import Generator
from datetime import date
from pathlib import Path
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import Engine, func, select
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.security import hash_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app

from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.user import User
from app.models.airport import Airport
from app.models.flight import Flight
from app.models.trip_flight import TripFlight


TEST_PASSWORD = "correct-password-123"
ORIGIN = {"Origin": "http://testserver"}

BASE_URL = "/api/v1/trips"

LISBON_ID = 2267057


@pytest.fixture
def associations_client(
    tmp_path: Path,
) -> Generator[
    tuple[TestClient, Engine, dict[str, str]],
    None,
    None,
]:
    """Create an isolated database with two users and travel records."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'trip_associations_api.db'}")

    Base.metadata.create_all(engine)

    with Session(engine) as session:
        session.add_all(
            [
                Airport(
                    id=100,
                    ident="TEST-LIS",
                    name="Test Lisbon Airport",
                    source_country_code=None,
                    country_code=None,
                    latitude=38.7,
                    longitude=-9.1,
                    type="large_airport",
                    scheduled_service=True,
                ),
                Airport(
                    id=200,
                    ident="TEST-BCN",
                    name="Test Barcelona Airport",
                    source_country_code=None,
                    country_code=None,
                    latitude=41.3,
                    longitude=2.1,
                    type="large_airport",
                    scheduled_service=True,
                ),
            ]
        )
        session.add(
            Country(
                code="PT",
                name="Portugal",
                alpha3_code="PRT",
                continent="EU",
            )
        )

        session.flush()

        session.add(
            City(
                id=LISBON_ID,
                country_code="PT",
                name="Lisbon",
                ascii_name="Lisbon",
                latitude=38.71667,
                longitude=-9.13333,
                population=517802,
                feature_code="PPLC",
            )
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

        own_trip = Trip(
            user_id=first_user.id,
            name="Portugal 2025",
        )

        other_trip = Trip(
            user_id=second_user.id,
            name="Private Trip",
        )

        second_own_trip = Trip(
            user_id=first_user.id,
            name="European Flights",
        )

        own_flight = Flight(
            user_id=first_user.id,
            departure_airport_id=100,
            arrival_airport_id=200,
            departure_on=date(2025, 7, 10),
            status="flown",
            flight_number="TP1234",
        )

        other_flight = Flight(
            user_id=second_user.id,
            departure_airport_id=200,
            arrival_airport_id=100,
            departure_on=date(2025, 8, 10),
            status="flown",
            flight_number="TP5678",
        )

        own_country_visit = CountryVisit(
            user_id=first_user.id,
            country_code="PT",
            started_on=date(2025, 7, 10),
            started_on_precision="day",
            ended_on=date(2025, 7, 15),
            ended_on_precision="day",
        )

        other_country_visit = CountryVisit(
            user_id=second_user.id,
            country_code="PT",
            started_on=date(2024, 8, 10),
            started_on_precision="day",
            ended_on=date(2024, 8, 15),
            ended_on_precision="day",
        )

        own_city_visit = CityVisit(
            user_id=first_user.id,
            city_id=LISBON_ID,
            started_on=date(2025, 7, 11),
            started_on_precision="day",
            ended_on=date(2025, 7, 14),
            ended_on_precision="day",
        )

        other_city_visit = CityVisit(
            user_id=second_user.id,
            city_id=LISBON_ID,
            started_on=date(2024, 8, 11),
            started_on_precision="day",
            ended_on=date(2024, 8, 14),
            ended_on_precision="day",
        )

        session.add_all(
            [
                own_trip,
                other_trip,
                second_own_trip,
                own_country_visit,
                other_country_visit,
                own_city_visit,
                other_city_visit,
                own_flight,
                other_flight,
            ]
        )

        session.flush()

        ids = {
            "own_trip": str(own_trip.id),
            "other_trip": str(other_trip.id),
            "own_country_visit": str(own_country_visit.id),
            "other_country_visit": str(other_country_visit.id),
            "own_city_visit": str(own_city_visit.id),
            "other_city_visit": str(other_city_visit.id),
            "second_own_trip": str(second_own_trip.id),
            "own_flight": str(own_flight.id),
            "other_flight": str(other_flight.id),
        }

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
        yield client, engine, ids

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
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text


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

    assert response.status_code == 200, response.text

    return {
        "Authorization": f"Bearer {response.json()['access_token']}",
    }


def country_url(trip_id: str) -> str:
    return f"{BASE_URL}/{trip_id}/country-visits"


def city_url(trip_id: str) -> str:
    return f"{BASE_URL}/{trip_id}/city-visits"


def flight_url(trip_id: str) -> str:
    """URL for explicitly associated flights in a Trip."""

    return f"{BASE_URL}/{trip_id}/flights"


def city_trips_url(city_id: int = LISBON_ID) -> str:
    return f"/api/v1/cities/{city_id}/trips"


# ---------------------------------------------------------
# Authentication
# ---------------------------------------------------------


@pytest.mark.parametrize(
    "method,suffix",
    [
        ("GET", "country-visits"),
        ("POST", "country-visits"),
        ("DELETE", f"country-visits/{uuid4()}"),
        ("GET", "city-visits"),
        ("POST", "city-visits"),
        ("DELETE", f"city-visits/{uuid4()}"),
    ],
)
def test_associations_require_authentication(
    associations_client,
    method: str,
    suffix: str,
) -> None:
    client, _, ids = associations_client

    response = client.request(
        method,
        f"{BASE_URL}/{ids['own_trip']}/{suffix}",
        headers=ORIGIN,
    )

    assert response.status_code == 401


def test_mobile_authentication_can_list_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    headers = login_mobile(client)

    response = client.get(
        country_url(ids["own_trip"]),
        headers=headers,
    )

    assert response.status_code == 200
    assert response.json()["total"] == 0


# ---------------------------------------------------------
# Empty lists
# ---------------------------------------------------------


def test_new_trip_has_no_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    for url in (
        country_url(ids["own_trip"]),
        city_url(ids["own_trip"]),
    ):
        response = client.get(url)

        assert response.status_code == 200
        assert response.json() == {
            "items": [],
            "total": 0,
        }


# ---------------------------------------------------------
# Country associations
# ---------------------------------------------------------


def test_country_visit_can_be_associated(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    response = client.post(
        country_url(ids["own_trip"]),
        json={
            "country_visit_id": ids["own_country_visit"],
        },
        headers=ORIGIN,
    )

    assert response.status_code == 201, response.text

    assert response.json() == {
        "trip_id": ids["own_trip"],
        "visit_id": ids["own_country_visit"],
    }

    listed = client.get(
        country_url(ids["own_trip"]),
    )

    assert listed.status_code == 200

    body = listed.json()

    assert body["total"] == 1
    assert body["items"][0]["id"] == ids["own_country_visit"]
    assert body["items"][0]["country_code"] == "PT"

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(TripCountryVisit))

    assert count == 1


def test_repeated_country_association_is_idempotent(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    url = country_url(ids["own_trip"])

    payload = {
        "country_visit_id": ids["own_country_visit"],
    }

    first = client.post(
        url,
        json=payload,
        headers=ORIGIN,
    )

    second = client.post(
        url,
        json=payload,
        headers=ORIGIN,
    )

    assert first.status_code == 201
    assert second.status_code == 200

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(TripCountryVisit))

    assert count == 1


def test_country_association_can_be_removed(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    url = country_url(ids["own_trip"])

    created = client.post(
        url,
        json={
            "country_visit_id": ids["own_country_visit"],
        },
        headers=ORIGIN,
    )

    assert created.status_code == 201

    deleted = client.delete(
        f"{url}/{ids['own_country_visit']}",
        headers=ORIGIN,
    )

    assert deleted.status_code == 204

    listed = client.get(url)

    assert listed.json()["total"] == 0

    with Session(engine) as session:
        visit = session.get(
            CountryVisit,
            UUID(ids["own_country_visit"]),
        )

    assert visit is not None


def test_removing_nonexistent_country_association_returns_404(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    response = client.delete(
        f"{country_url(ids['own_trip'])}/{ids['own_country_visit']}",
        headers=ORIGIN,
    )

    assert response.status_code == 404


# ---------------------------------------------------------
# City associations
# ---------------------------------------------------------


def test_city_visit_can_be_associated(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    response = client.post(
        city_url(ids["own_trip"]),
        json={
            "city_visit_id": ids["own_city_visit"],
        },
        headers=ORIGIN,
    )

    assert response.status_code == 201, response.text

    listed = client.get(
        city_url(ids["own_trip"]),
    )

    assert listed.status_code == 200

    body = listed.json()

    assert body["total"] == 1

    visit = body["items"][0]

    assert visit["id"] == ids["own_city_visit"]
    assert visit["city_name"] == "Lisbon"
    assert visit["country_code"] == "PT"
    assert visit["country_name"] == "Portugal"

    # A city association must never create a country association.
    countries = client.get(
        country_url(ids["own_trip"]),
    )

    assert countries.json()["total"] == 0

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(TripCityVisit))

    assert count == 1


def test_repeated_city_association_is_idempotent(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    url = city_url(ids["own_trip"])

    payload = {
        "city_visit_id": ids["own_city_visit"],
    }

    first = client.post(url, json=payload, headers=ORIGIN)
    second = client.post(url, json=payload, headers=ORIGIN)

    assert first.status_code == 201
    assert second.status_code == 200

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(TripCityVisit))

    assert count == 1


def test_city_association_can_be_removed(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    url = city_url(ids["own_trip"])

    client.post(
        url,
        json={
            "city_visit_id": ids["own_city_visit"],
        },
        headers=ORIGIN,
    )

    deleted = client.delete(
        f"{url}/{ids['own_city_visit']}",
        headers=ORIGIN,
    )

    assert deleted.status_code == 204

    listed = client.get(url)

    assert listed.json()["total"] == 0

    with Session(engine) as session:
        visit = session.get(
            CityVisit,
            UUID(ids["own_city_visit"]),
        )

    assert visit is not None


# ---------------------------------------------------------
# Authorization
# ---------------------------------------------------------


@pytest.mark.parametrize(
    "kind,visit_key",
    [
        ("country-visits", "other_country_visit"),
        ("city-visits", "other_city_visit"),
    ],
)
def test_cannot_associate_another_users_visits(
    associations_client,
    kind: str,
    visit_key: str,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    payload_key = "country_visit_id" if kind == "country-visits" else "city_visit_id"

    response = client.post(
        f"{BASE_URL}/{ids['own_trip']}/{kind}",
        json={
            payload_key: ids[visit_key],
        },
        headers=ORIGIN,
    )

    assert response.status_code == 404

    with Session(engine) as session:
        country_count = session.scalar(select(func.count()).select_from(TripCountryVisit))

        city_count = session.scalar(select(func.count()).select_from(TripCityVisit))

    assert country_count == 0
    assert city_count == 0


@pytest.mark.parametrize(
    "kind,visit_key",
    [
        ("country-visits", "own_country_visit"),
        ("city-visits", "own_city_visit"),
    ],
)
def test_cannot_associate_visits_with_another_users_trip(
    associations_client,
    kind: str,
    visit_key: str,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    payload_key = "country_visit_id" if kind == "country-visits" else "city_visit_id"

    response = client.post(
        f"{BASE_URL}/{ids['other_trip']}/{kind}",
        json={
            payload_key: ids[visit_key],
        },
        headers=ORIGIN,
    )

    assert response.status_code == 404


@pytest.mark.parametrize(
    "kind",
    [
        "country-visits",
        "city-visits",
    ],
)
def test_cannot_list_another_users_trip_associations(
    associations_client,
    kind: str,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    response = client.get(
        f"{BASE_URL}/{ids['other_trip']}/{kind}",
    )

    assert response.status_code == 404


@pytest.mark.parametrize(
    "kind,visit_key",
    [
        ("country-visits", "other_country_visit"),
        ("city-visits", "other_city_visit"),
    ],
)
def test_cannot_remove_another_users_visits(
    associations_client,
    kind: str,
    visit_key: str,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    response = client.delete(
        f"{BASE_URL}/{ids['own_trip']}/{kind}/{ids[visit_key]}",
        headers=ORIGIN,
    )

    assert response.status_code == 404


# ---------------------------------------------------------
# Referential integrity
# ---------------------------------------------------------


def test_deleting_trip_preserves_visits(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    assert (
        client.post(
            country_url(ids["own_trip"]),
            json={"country_visit_id": ids["own_country_visit"]},
            headers=ORIGIN,
        ).status_code
        == 201
    )

    assert (
        client.post(
            city_url(ids["own_trip"]),
            json={"city_visit_id": ids["own_city_visit"]},
            headers=ORIGIN,
        ).status_code
        == 201
    )

    deleted = client.delete(
        f"{BASE_URL}/{ids['own_trip']}",
        headers=ORIGIN,
    )

    assert deleted.status_code == 204

    with Session(engine) as session:
        trip = session.get(Trip, UUID(ids["own_trip"]))

        country_visit = session.get(
            CountryVisit,
            UUID(ids["own_country_visit"]),
        )

        city_visit = session.get(
            CityVisit,
            UUID(ids["own_city_visit"]),
        )

        country_associations = session.scalar(select(func.count()).select_from(TripCountryVisit))

        city_associations = session.scalar(select(func.count()).select_from(TripCityVisit))

    assert trip is None
    assert country_visit is not None
    assert city_visit is not None

    assert country_associations == 0
    assert city_associations == 0


def test_deleting_country_visit_removes_association(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    client.post(
        country_url(ids["own_trip"]),
        json={"country_visit_id": ids["own_country_visit"]},
        headers=ORIGIN,
    )

    response = client.delete(
        f"/api/v1/country-visits/{ids['own_country_visit']}",
        headers=ORIGIN,
    )

    assert response.status_code == 204

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(TripCountryVisit))

        trip = session.get(
            Trip,
            UUID(ids["own_trip"]),
        )

    assert count == 0
    assert trip is not None


def test_deleting_city_visit_removes_association(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    login_web(client)

    client.post(
        city_url(ids["own_trip"]),
        json={"city_visit_id": ids["own_city_visit"]},
        headers=ORIGIN,
    )

    response = client.delete(
        f"/api/v1/city-visits/{ids['own_city_visit']}",
        headers=ORIGIN,
    )

    assert response.status_code == 204

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(TripCityVisit))

        trip = session.get(
            Trip,
            UUID(ids["own_trip"]),
        )

    assert count == 0
    assert trip is not None


# ---------------------------------------------------------
# Validation
# ---------------------------------------------------------


def test_invalid_association_payload_returns_422(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    response = client.post(
        country_url(ids["own_trip"]),
        json={
            "country_visit_id": "invalid-uuid",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 422


def test_unknown_trip_returns_404(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get(
        country_url(str(uuid4())),
    )

    assert response.status_code == 404


def test_country_visit_can_belong_to_multiple_trips(
    associations_client,
) -> None:
    """Removing one association must preserve other Trip links."""

    client, engine, ids = associations_client

    login_web(client)

    with Session(engine) as session:
        original_trip = session.get(
            Trip,
            UUID(ids["own_trip"]),
        )

        second_trip = Trip(
            user_id=original_trip.user_id,
            name="Europe 2025",
        )

        session.add(second_trip)
        session.commit()

        second_trip_id = str(second_trip.id)

    visit_id = ids["own_country_visit"]

    for trip_id in (ids["own_trip"], second_trip_id):
        response = client.post(
            country_url(trip_id),
            json={"country_visit_id": visit_id},
            headers=ORIGIN,
        )

        assert response.status_code == 201

    # Both Trips reference the same independent visit.
    with Session(engine) as session:
        associations = session.scalars(
            select(TripCountryVisit).where(TripCountryVisit.country_visit_id == UUID(visit_id))
        ).all()

        assert len(associations) == 2

    # Remove the association from only the first Trip.
    removed = client.delete(
        f"{country_url(ids['own_trip'])}/{visit_id}",
        headers=ORIGIN,
    )

    assert removed.status_code == 204

    first_list = client.get(country_url(ids["own_trip"]))
    second_list = client.get(country_url(second_trip_id))

    assert first_list.json()["total"] == 0
    assert second_list.json()["total"] == 1

    assert second_list.json()["items"][0]["id"] == visit_id

    # The original visit still exists.
    with Session(engine) as session:
        assert session.get(CountryVisit, UUID(visit_id)) is not None


def test_city_visit_can_belong_to_multiple_trips(
    associations_client,
) -> None:
    """A city visit remains available to every associated Trip."""

    client, engine, ids = associations_client

    login_web(client)

    with Session(engine) as session:
        original_trip = session.get(
            Trip,
            UUID(ids["own_trip"]),
        )

        second_trip = Trip(
            user_id=original_trip.user_id,
            name="Another Portugal Trip",
        )

        session.add(second_trip)
        session.commit()

        second_trip_id = str(second_trip.id)

    visit_id = ids["own_city_visit"]

    for trip_id in (ids["own_trip"], second_trip_id):
        response = client.post(
            city_url(trip_id),
            json={"city_visit_id": visit_id},
            headers=ORIGIN,
        )

        assert response.status_code == 201

    # Delete only the first Trip.
    deleted = client.delete(
        f"{BASE_URL}/{ids['own_trip']}",
        headers=ORIGIN,
    )

    assert deleted.status_code == 204

    # The second Trip must retain the association.
    remaining = client.get(city_url(second_trip_id))

    assert remaining.status_code == 200
    assert remaining.json()["total"] == 1

    assert remaining.json()["items"][0]["id"] == visit_id

    with Session(engine) as session:
        assert session.get(CityVisit, UUID(visit_id)) is not None

        associations = session.scalars(
            select(TripCityVisit).where(TripCityVisit.city_visit_id == UUID(visit_id))
        ).all()

        assert len(associations) == 1
        assert associations[0].trip_id == UUID(second_trip_id)


@pytest.mark.parametrize(
    "kind,visit_key",
    [
        ("country-visits", "own_country_visit"),
        ("city-visits", "own_city_visit"),
    ],
)
def test_cannot_remove_associations_from_another_users_trip(
    associations_client,
    kind: str,
    visit_key: str,
) -> None:
    """Users cannot modify associations of Trips they do not own."""

    client, _, ids = associations_client

    login_web(client)

    response = client.delete(
        f"{BASE_URL}/{ids['other_trip']}/{kind}/{ids[visit_key]}",
        headers=ORIGIN,
    )

    assert response.status_code == 404


# ---------------------------------------------------------
# Country-associated Trips
# ---------------------------------------------------------

COUNTRY_TRIPS_URL = "/api/v1/countries/PT/trips"


def test_country_trips_empty_without_explicit_associations(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text
    assert response.json() == {
        "items": [],
        "total": 0,
    }


def test_country_trips_include_explicit_country_visit_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    created = client.post(
        country_url(ids["own_trip"]),
        json={
            "country_visit_id": ids["own_country_visit"],
        },
        headers=ORIGIN,
    )

    assert created.status_code == 201, created.text

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 1
    assert len(body["items"]) == 1

    trip = body["items"][0]

    assert trip["id"] == ids["own_trip"]
    assert trip["name"] == "Portugal 2025"


def test_country_trips_include_explicit_city_visit_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    created = client.post(
        city_url(ids["own_trip"]),
        json={
            "city_visit_id": ids["own_city_visit"],
        },
        headers=ORIGIN,
    )

    assert created.status_code == 201, created.text

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 1
    assert body["items"][0]["id"] == ids["own_trip"]

    # Associating a city visit does not associate a country visit.
    country_associations = client.get(
        country_url(ids["own_trip"]),
    )

    assert country_associations.status_code == 200
    assert country_associations.json()["total"] == 0


def test_country_trips_deduplicate_country_and_city_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    country_response = client.post(
        country_url(ids["own_trip"]),
        json={
            "country_visit_id": ids["own_country_visit"],
        },
        headers=ORIGIN,
    )

    assert country_response.status_code == 201

    city_response = client.post(
        city_url(ids["own_trip"]),
        json={
            "city_visit_id": ids["own_city_visit"],
        },
        headers=ORIGIN,
    )

    assert city_response.status_code == 201

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 1
    assert len(body["items"]) == 1
    assert body["items"][0]["id"] == ids["own_trip"]


def test_country_trips_exclude_other_users_trips(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    with Session(engine) as session:
        session.add(
            TripCountryVisit(
                trip_id=UUID(ids["other_trip"]),
                country_visit_id=UUID(ids["other_country_visit"]),
            )
        )

        session.commit()

    login_web(client)

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text
    assert response.json() == {
        "items": [],
        "total": 0,
    }

    # The second user can see their own associated Trip.
    login_web(client, username="anotheruser")

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 1
    assert body["items"][0]["id"] == ids["other_trip"]


def test_country_trips_require_authentication(
    associations_client,
) -> None:
    client, _, _ = associations_client

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 401


def test_mobile_user_can_list_country_trips(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    # Prepare an existing association without creating a Web session.
    with Session(engine) as session:
        session.add(
            TripCountryVisit(
                trip_id=UUID(ids["own_trip"]),
                country_visit_id=UUID(ids["own_country_visit"]),
            )
        )
        session.commit()

    # Authenticate using the Mobile flow only.
    headers = login_mobile(client)

    response = client.get(
        COUNTRY_TRIPS_URL,
        headers=headers,
    )

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 1
    assert len(body["items"]) == 1
    assert body["items"][0]["id"] == ids["own_trip"]


def test_country_trips_normalize_country_code(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get("/api/v1/countries/pt/trips")

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "total": 0,
    }


def test_country_trips_return_404_for_unknown_country(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get("/api/v1/countries/ZZ/trips")

    assert response.status_code == 404
    assert response.json()["detail"] == "Country not found."


def test_country_trips_ignore_cross_user_associations(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    with Session(engine) as session:
        session.add(
            TripCountryVisit(
                trip_id=UUID(ids["own_trip"]),
                country_visit_id=UUID(ids["other_country_visit"]),
            )
        )
        session.add(
            TripCityVisit(
                trip_id=UUID(ids["own_trip"]),
                city_visit_id=UUID(ids["other_city_visit"]),
            )
        )
        session.commit()

    login_web(client)

    response = client.get(COUNTRY_TRIPS_URL)

    assert response.status_code == 200, response.text
    assert response.json() == {
        "items": [],
        "total": 0,
    }


# ---------------------------------------------------------
# Trips associated with a city
# ---------------------------------------------------------


def test_city_trips_empty_without_explicit_associations(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get(city_trips_url())

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "total": 0,
    }


def test_city_trips_include_explicit_city_visit_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    association_response = client.post(
        city_url(ids["own_trip"]),
        json={
            "city_visit_id": ids["own_city_visit"],
        },
        headers=ORIGIN,
    )

    assert association_response.status_code in (200, 201)

    response = client.get(city_trips_url())

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1
    assert len(body["items"]) == 1

    trip = body["items"][0]

    assert trip["id"] == ids["own_trip"]
    assert trip["name"] == "Portugal 2025"

    assert "started_on" in trip
    assert "started_on_precision" in trip
    assert "ended_on" in trip
    assert "ended_on_precision" in trip


def test_city_trips_exclude_country_only_associations(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    association_response = client.post(
        country_url(ids["own_trip"]),
        json={
            "country_visit_id": ids["own_country_visit"],
        },
        headers=ORIGIN,
    )

    assert association_response.status_code in (200, 201)

    response = client.get(city_trips_url())

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "total": 0,
    }


def test_city_trips_deduplicate_multiple_visits_to_same_city(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    # Add a second independent visit to Lisbon.
    with Session(engine) as session:
        existing_visit = session.get(
            CityVisit,
            UUID(ids["own_city_visit"]),
        )

        assert existing_visit is not None

        second_visit = CityVisit(
            user_id=existing_visit.user_id,
            city_id=LISBON_ID,
            started_on=date(2026, 6, 10),
            started_on_precision="day",
            ended_on=date(2026, 6, 15),
            ended_on_precision="day",
        )

        session.add(second_visit)
        session.flush()

        second_visit_id = str(second_visit.id)

        session.commit()

    login_web(client)

    for visit_id in (
        ids["own_city_visit"],
        second_visit_id,
    ):
        association_response = client.post(
            city_url(ids["own_trip"]),
            json={"city_visit_id": visit_id},
            headers=ORIGIN,
        )

        assert association_response.status_code in (200, 201)

    response = client.get(city_trips_url())

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1
    assert len(body["items"]) == 1
    assert body["items"][0]["id"] == ids["own_trip"]


def test_city_trips_exclude_associations_to_other_cities(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    # Porto exists independently of Lisbon.
    porto_id = 2735943

    with Session(engine) as session:
        trip = session.get(
            Trip,
            UUID(ids["own_trip"]),
        )

        assert trip is not None

        session.add(
            City(
                id=porto_id,
                country_code="PT",
                name="Porto",
                ascii_name="Porto",
                latitude=41.14961,
                longitude=-8.61099,
                population=249633,
                feature_code="PPLA",
            )
        )

        session.flush()

        porto_visit = CityVisit(
            user_id=trip.user_id,
            city_id=porto_id,
            started_on=date(2025, 9, 10),
            started_on_precision="day",
            ended_on=date(2025, 9, 12),
            ended_on_precision="day",
        )

        session.add(porto_visit)
        session.flush()

        session.add(
            TripCityVisit(
                trip_id=trip.id,
                city_visit_id=porto_visit.id,
            )
        )

        session.commit()

    login_web(client)

    lisbon_response = client.get(city_trips_url())

    assert lisbon_response.status_code == 200
    assert lisbon_response.json()["total"] == 0

    porto_response = client.get(city_trips_url(porto_id))

    assert porto_response.status_code == 200
    assert porto_response.json()["total"] == 1
    assert porto_response.json()["items"][0]["id"] == ids["own_trip"]


def test_city_trips_exclude_other_users_trips(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    # Explicit association owned entirely by another user.
    with Session(engine) as session:
        session.add(
            TripCityVisit(
                trip_id=UUID(ids["other_trip"]),
                city_visit_id=UUID(ids["other_city_visit"]),
            )
        )

        session.commit()

    login_web(client)

    response = client.get(city_trips_url())

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "total": 0,
    }


def test_city_trips_ignore_cross_user_associations(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    # Deliberately inconsistent association:
    # first user's Trip linked to second user's CityVisit.
    #
    # Such a relationship should normally be rejected by the
    # association API. The listing query must still be defensive.
    with Session(engine) as session:
        session.add(
            TripCityVisit(
                trip_id=UUID(ids["own_trip"]),
                city_visit_id=UUID(ids["other_city_visit"]),
            )
        )

        session.commit()

    login_web(client)

    response = client.get(city_trips_url())

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "total": 0,
    }


def test_city_trips_require_authentication(
    associations_client,
) -> None:
    client, _, _ = associations_client

    response = client.get(city_trips_url())

    assert response.status_code == 401


def test_city_trips_return_404_for_unknown_city(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get(city_trips_url(999999999))

    assert response.status_code == 404
    assert response.json()["detail"] == "City not found."


def test_city_trips_reject_invalid_city_id(
    associations_client,
) -> None:
    client, _, _ = associations_client

    login_web(client)

    response = client.get("/api/v1/cities/not-a-number/trips")

    assert response.status_code == 422


def test_mobile_user_can_list_city_trips(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    # Insert the association directly before mobile authentication.
    # Avoid mixing web cookies and mobile bearer authentication
    # in the same client flow.
    with Session(engine) as session:
        session.add(
            TripCityVisit(
                trip_id=UUID(ids["own_trip"]),
                city_visit_id=UUID(ids["own_city_visit"]),
            )
        )

        session.commit()

    headers = login_mobile(client)

    response = client.get(
        city_trips_url(),
        headers=headers,
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1
    assert body["items"][0]["id"] == ids["own_trip"]


def test_city_trips_do_not_infer_associations_from_dates(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    with Session(engine) as session:
        trip = session.get(
            Trip,
            UUID(ids["own_trip"]),
        )

        assert trip is not None

        # These dates overlap with the existing Lisbon visit.
        trip.started_on = date(2025, 7, 10)
        trip.started_on_precision = "day"
        trip.ended_on = date(2025, 7, 15)
        trip.ended_on_precision = "day"

        session.commit()

    login_web(client)

    response = client.get(city_trips_url())

    assert response.status_code == 200
    assert response.json() == {
        "items": [],
        "total": 0,
    }


# ---------------------------------------------------------
# Flight associations
# ---------------------------------------------------------


@pytest.mark.parametrize(
    "method,suffix",
    [
        ("GET", "flights"),
        ("POST", "flights"),
        ("DELETE", f"flights/{uuid4()}"),
    ],
)
def test_flight_associations_require_authentication(
    associations_client,
    method: str,
    suffix: str,
) -> None:
    client, _, ids = associations_client

    response = client.request(
        method,
        f"{BASE_URL}/{ids['own_trip']}/{suffix}",
        headers=ORIGIN,
    )

    assert response.status_code == 401


def test_add_existing_flight_to_trip(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    headers = login_mobile(client)

    response = client.post(
        flight_url(ids["own_trip"]),
        json={"flight_id": ids["own_flight"]},
        headers=headers,
    )

    assert response.status_code == 201, response.text

    assert response.json() == {
        "trip_id": ids["own_trip"],
        "flight_id": ids["own_flight"],
    }

    with Session(engine) as session:
        associations = session.scalars(select(TripFlight)).all()

        assert len(associations) == 1
        assert str(associations[0].trip_id) == ids["own_trip"]
        assert str(associations[0].flight_id) == ids["own_flight"]


def test_adding_same_flight_twice_is_idempotent(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    headers = login_mobile(client)
    url = flight_url(ids["own_trip"])
    payload = {"flight_id": ids["own_flight"]}

    first = client.post(
        url,
        json=payload,
        headers=headers,
    )

    second = client.post(
        url,
        json=payload,
        headers=headers,
    )

    assert first.status_code == 201
    assert second.status_code == 200

    assert first.json() == second.json()

    with Session(engine) as session:
        associations = session.scalars(select(TripFlight)).all()

        assert len(associations) == 1


def test_list_trip_flights(
    associations_client,
) -> None:
    client, _, ids = associations_client

    headers = login_mobile(client)
    url = flight_url(ids["own_trip"])

    client.post(
        url,
        json={"flight_id": ids["own_flight"]},
        headers=headers,
    )

    response = client.get(
        url,
        headers=headers,
    )

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 1
    assert len(body["items"]) == 1

    flight = body["items"][0]

    assert flight["id"] == ids["own_flight"]
    assert flight["departure_airport_id"] == 100
    assert flight["arrival_airport_id"] == 200
    assert flight["flight_number"] == "TP1234"


def test_same_flight_can_be_associated_with_multiple_trips(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    headers = login_mobile(client)

    first = client.post(
        flight_url(ids["own_trip"]),
        json={"flight_id": ids["own_flight"]},
        headers=headers,
    )

    second = client.post(
        flight_url(ids["second_own_trip"]),
        json={"flight_id": ids["own_flight"]},
        headers=headers,
    )

    assert first.status_code == 201
    assert second.status_code == 201

    with Session(engine) as session:
        associations = session.scalars(
            select(TripFlight).where(TripFlight.flight_id == UUID(ids["own_flight"]))
        ).all()

        assert len(associations) == 2

        assert {str(association.trip_id) for association in associations} == {
            ids["own_trip"],
            ids["second_own_trip"],
        }


def test_cannot_associate_another_users_flight(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    headers = login_mobile(client)

    response = client.post(
        flight_url(ids["own_trip"]),
        json={"flight_id": ids["other_flight"]},
        headers=headers,
    )

    assert response.status_code == 404

    with Session(engine) as session:
        assert session.scalars(select(TripFlight)).all() == []


def test_cannot_associate_flight_with_another_users_trip(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    headers = login_mobile(client)

    response = client.post(
        flight_url(ids["other_trip"]),
        json={"flight_id": ids["own_flight"]},
        headers=headers,
    )

    assert response.status_code == 404

    with Session(engine) as session:
        assert session.scalars(select(TripFlight)).all() == []


def test_cannot_list_another_users_trip_flights(
    associations_client,
) -> None:
    client, _, ids = associations_client

    headers = login_mobile(client)

    response = client.get(
        flight_url(ids["other_trip"]),
        headers=headers,
    )

    assert response.status_code == 404


def test_remove_trip_flight_preserves_original_flight(
    associations_client,
) -> None:
    client, engine, ids = associations_client

    headers = login_mobile(client)
    url = flight_url(ids["own_trip"])

    created = client.post(
        url,
        json={"flight_id": ids["own_flight"]},
        headers=headers,
    )

    assert created.status_code == 201

    removed = client.delete(
        f"{url}/{ids['own_flight']}",
        headers=headers,
    )

    assert removed.status_code == 204

    listed = client.get(
        url,
        headers=headers,
    )

    assert listed.status_code == 200
    assert listed.json()["total"] == 0

    # The independent Flight must still exist.
    flight_response = client.get(
        f"/api/v1/flights/{ids['own_flight']}",
        headers=headers,
    )

    assert flight_response.status_code == 200

    with Session(engine) as session:
        assert (
            session.get(
                Flight,
                UUID(ids["own_flight"]),
            )
            is not None
        )


def test_remove_missing_trip_flight_returns_404(
    associations_client,
) -> None:
    client, _, ids = associations_client

    headers = login_mobile(client)

    response = client.delete(
        f"{flight_url(ids['own_trip'])}/{ids['own_flight']}",
        headers=headers,
    )

    assert response.status_code == 404


def test_cannot_remove_flight_from_private_trip(
    associations_client,
) -> None:
    client, _, ids = associations_client

    headers = login_mobile(client)

    response = client.delete(
        f"{flight_url(ids['other_trip'])}/{ids['other_flight']}",
        headers=headers,
    )

    assert response.status_code == 404


def test_trip_flight_create_rejects_extra_fields(
    associations_client,
) -> None:
    client, _, ids = associations_client

    headers = login_mobile(client)

    response = client.post(
        flight_url(ids["own_trip"]),
        json={
            "flight_id": ids["own_flight"],
            "user_id": str(uuid4()),
        },
        headers=headers,
    )

    assert response.status_code == 422


def test_web_user_can_manage_trip_flights(
    associations_client,
) -> None:
    client, _, ids = associations_client

    login_web(client)

    url = flight_url(ids["own_trip"])

    created = client.post(
        url,
        json={"flight_id": ids["own_flight"]},
        headers=ORIGIN,
    )

    assert created.status_code == 201, created.text

    listed = client.get(url)

    assert listed.status_code == 200
    assert listed.json()["total"] == 1

    removed = client.delete(
        f"{url}/{ids['own_flight']}",
        headers=ORIGIN,
    )

    assert removed.status_code == 204


def test_trip_association_lists_exclude_cross_user_records(
    associations_client,
) -> None:
    """Never expose another user's records through invalid associations."""

    client, engine, ids = associations_client

    own_trip_id = UUID(ids["own_trip"])

    # ---------------------------------------------------------
    # 1. Insert deliberately inconsistent associations
    # ---------------------------------------------------------

    with Session(engine) as session:
        session.add_all(
            [
                TripCountryVisit(
                    trip_id=own_trip_id,
                    country_visit_id=UUID(ids["other_country_visit"]),
                ),
                TripCityVisit(
                    trip_id=own_trip_id,
                    city_visit_id=UUID(ids["other_city_visit"]),
                ),
                TripFlight(
                    trip_id=own_trip_id,
                    flight_id=UUID(ids["other_flight"]),
                ),
            ]
        )

        session.commit()

    # ---------------------------------------------------------
    # 2. Authenticate as the Trip owner
    # ---------------------------------------------------------

    login_web(client)

    # ---------------------------------------------------------
    # 3. Request associated country visits
    # ---------------------------------------------------------

    country_response = client.get(country_url(ids["own_trip"]))

    assert country_response.status_code == 200

    assert country_response.json() == {
        "items": [],
        "total": 0,
    }

    # ---------------------------------------------------------
    # 4. Request associated city visits
    # ---------------------------------------------------------

    city_response = client.get(city_url(ids["own_trip"]))

    assert city_response.status_code == 200

    assert city_response.json() == {
        "items": [],
        "total": 0,
    }

    # ---------------------------------------------------------
    # 5. Request associated flights
    # ---------------------------------------------------------

    flight_response = client.get(flight_url(ids["own_trip"]))

    assert flight_response.status_code == 200

    assert flight_response.json() == {
        "items": [],
        "total": 0,
    }

    # ---------------------------------------------------------
    # 6. Confirm invalid links were not silently removed
    # ---------------------------------------------------------

    with Session(engine) as session:
        country_link = session.get(
            TripCountryVisit,
            (
                own_trip_id,
                UUID(ids["other_country_visit"]),
            ),
        )

        city_link = session.get(
            TripCityVisit,
            (
                own_trip_id,
                UUID(ids["other_city_visit"]),
            ),
        )

        flight_link = session.get(
            TripFlight,
            (
                own_trip_id,
                UUID(ids["other_flight"]),
            ),
        )

        assert country_link is not None
        assert city_link is not None
        assert flight_link is not None
