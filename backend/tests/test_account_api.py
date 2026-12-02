"""Integration tests for authenticated personal account endpoints."""

import json
from collections.abc import Generator
from datetime import date, time
from pathlib import Path
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.auth_constants import WEB_SESSION_COOKIE
from app.core.config import Settings, get_settings
from app.core.security import hash_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.airline import Airline
from app.models.airport import Airport
from app.models.auth_session import AuthSession
from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.flight import Flight
from app.models.residence import Residence
from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight
from app.models.user import User
from app.models.user_continent_override import UserContinentOverride
from app.models.user_preferences import UserPreferences
from app.models.wishlist_entry import WishlistEntry
from app.repositories.personal_import import (
    PersonalImportIntegrityError,
    PersonalImportRepository,
)
from app.schemas.personal_export import PersonalExport
from app.schemas.personal_import import (
    PersonalImportDocumentError,
    parse_personal_import,
)
from app.services.continent_assignment_policy import (
    CONTINENT_ASSIGNMENT_OPTIONS,
)
from app.services.personal_import_plan import (
    PersonalImportConflictCode,
    PersonalImportPlan,
    PersonalImportRecordKind,
)
from app.services.personal_import_planning import (
    build_personal_import_plan,
)
from app.services.personal_import_references import (
    CatalogReferenceKind,
    CatalogResolutionIssue,
    CatalogResolutionIssueCode,
    PersonalImportReferenceResolver,
)
from app.services.personal_import_remapping import (
    remap_personal_import,
)
from app.services.personal_import_validation import (
    validate_personal_import,
)

BASE_URL = "/api/v1/account/me"
TEST_PASSWORD = "correct-password-123"
PASSWORD_URL = "/api/v1/account/me/change-password"
NEW_PASSWORD = "updated-password-456"
PREFERENCES_URL = "/api/v1/account/preferences"
EXPORT_URL = "/api/v1/account/export"
DELETE_ACCOUNT_URL = "/api/v1/account/me"

DEFAULT_PREFERENCES = {
    "appearance": "dark",
    "language": "en",
    "distance_unit": "km",
    "country_counting_system": "un195",
}
CONTINENT_ASSIGNMENTS_URL = "/api/v1/account/continent-assignments"
IMPORT_PREVIEW_URL = "/api/v1/account/import/preview"
IMPORT_URL = "/api/v1/account/import"

IMPORT_PREVIEW_TOKEN_HEADER = "X-Import-Preview-Token"

IMPORT_RECORD_COLLECTIONS = (
    "country_visits",
    "city_visits",
    "flights",
    "trips",
    "residences",
    "wishlist_entries",
)
ORIGIN = {"Origin": "http://testserver"}


@pytest.fixture
def account_client(
    tmp_path: Path,
) -> Generator[tuple[TestClient, Engine], None, None]:
    """Create an isolated account API environment with two users."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'account_api.db'}")

    Base.metadata.create_all(engine)

    with Session(engine) as session:
        session.add_all(
            [
                User(
                    username="goncalo",
                    email="goncalo@example.com",
                    display_name="Gonçalo",
                    password_hash=hash_password(TEST_PASSWORD),
                ),
                User(
                    username="anotheruser",
                    email="another@example.com",
                    display_name="Another User",
                    password_hash=hash_password(TEST_PASSWORD),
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
        yield client, engine

    app.dependency_overrides.clear()
    engine.dispose()


@pytest.fixture
def continent_client(
    account_client: tuple[TestClient, Engine],
) -> tuple[TestClient, Engine]:
    """Account API environment with configurable catalog countries."""

    client, engine = account_client

    catalog_path = Path(__file__).resolve().parents[1] / "app" / "data" / "countries.json"

    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))

    with Session(engine) as session:
        countries = [
            Country(
                code=entry["code"],
                alpha3_code=entry["alpha3_code"],
                name=entry["name"],
                continent=entry["continent"],
            )
            for entry in catalog
            if entry["code"] in CONTINENT_ASSIGNMENT_OPTIONS
        ]

        session.add_all(countries)
        session.commit()

    return client, engine


def login_web(
    client: TestClient,
    username: str = "goncalo",
) -> None:
    """Authenticate with a persistent Web session."""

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
    """Authenticate and return Mobile Bearer credentials."""

    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": username,
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text

    return {
        "Authorization": f"Bearer {response.json()['access_token']}",
    }


def _preview_personal_import(
    client: TestClient,
    content: bytes,
    *,
    include_preferences: bool = False,
):
    """Submit a native document for import analysis."""

    return client.post(
        IMPORT_PREVIEW_URL,
        params={
            "include_preferences": include_preferences,
        },
        content=content,
        headers={
            **ORIGIN,
            "Content-Type": "application/json",
        },
    )


def _confirm_personal_import(
    client: TestClient,
    content: bytes,
    *,
    preview_token: str,
    include_preferences: bool = False,
):
    """Confirm a previously analyzed native import."""

    return client.post(
        IMPORT_URL,
        params={
            "include_preferences": include_preferences,
        },
        content=content,
        headers={
            **ORIGIN,
            "Content-Type": "application/json",
            IMPORT_PREVIEW_TOKEN_HEADER: preview_token,
        },
    )


def _export_personal_data(
    client: TestClient,
) -> dict:
    """Return the authenticated user's exported personal data."""

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    return response.json()["data"]


def test_get_account_requires_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    response = client.get(BASE_URL)

    assert response.status_code == 401


def test_get_account_with_web_session(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.get(BASE_URL)

    assert response.status_code == 200

    body = response.json()

    assert body["username"] == "goncalo"
    assert body["display_name"] == "Gonçalo"
    assert body["email"] == "goncalo@example.com"
    assert body["is_admin"] is False

    assert body["id"]

    assert set(body) == {
        "id",
        "username",
        "display_name",
        "email",
        "is_admin",
    }

    assert response.headers["cache-control"] == "no-store"


def test_get_account_with_mobile_token(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    headers = login_mobile(client)

    response = client.get(
        BASE_URL,
        headers=headers,
    )

    assert response.status_code == 200

    body = response.json()

    assert body["username"] == "goncalo"
    assert body["email"] == "goncalo@example.com"
    assert body["display_name"] == "Gonçalo"


def test_patch_account_updates_only_supplied_fields(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "display_name": "Gonçalo Fonseca",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["username"] == "goncalo"
    assert body["display_name"] == "Gonçalo Fonseca"
    assert body["email"] == "goncalo@example.com"

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None
        assert user.display_name == "Gonçalo Fonseca"


def test_patch_account_can_clear_optional_fields(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "email": None,
            "display_name": None,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text

    assert response.json()["email"] is None
    assert response.json()["display_name"] is None

    # Authentication must continue working with nullable fields.
    me_response = client.get("/api/v1/auth/me")

    assert me_response.status_code == 200
    assert me_response.json()["display_name"] is None


def test_patch_account_with_mobile_token(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    headers = login_mobile(client)

    response = client.patch(
        BASE_URL,
        json={
            "username": "new_username",
            "email": "NEW@EXAMPLE.COM",
        },
        headers=headers,
    )

    assert response.status_code == 200, response.text

    assert response.json()["username"] == "new_username"
    assert response.json()["email"] == "new@example.com"

    me_response = client.get(
        "/api/v1/auth/mobile/me",
        headers=headers,
    )

    assert me_response.status_code == 200
    assert me_response.json()["username"] == "new_username"


def test_patch_account_rejects_duplicate_username(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "username": "anotheruser",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 409

    assert response.json()["detail"] == ("Username is already in use.")

    me_response = client.get(BASE_URL)

    assert me_response.json()["username"] == "goncalo"


def test_patch_account_rejects_duplicate_email(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "email": "ANOTHER@EXAMPLE.COM",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 409

    assert response.json()["detail"] == ("Email is already in use.")


@pytest.mark.parametrize(
    "payload",
    [
        {"username": None},
        {"username": "ab"},
        {"username": "invalid username"},
        {"username": "invalid!"},
        {"email": "invalid-email"},
        {"display_name": "a" * 101},
        {"is_admin": True},
        {"is_active": False},
        {"password_hash": "malicious-value"},
    ],
)
def test_patch_account_rejects_invalid_fields(
    account_client: tuple[TestClient, Engine],
    payload: dict,
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json=payload,
        headers=ORIGIN,
    )

    assert response.status_code == 422


def test_patch_account_requires_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    response = client.patch(
        BASE_URL,
        json={
            "display_name": "Unauthorized",
        },
    )

    assert response.status_code == 401


def test_patch_account_rejects_cross_origin_web_request(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "display_name": "Malicious Change",
        },
        headers={
            "Origin": "https://evil.example",
        },
    )

    assert response.status_code == 403

    assert response.json()["detail"] == ("Invalid request origin.")

    me_response = client.get(BASE_URL)

    assert me_response.status_code == 200
    assert me_response.json()["display_name"] == "Gonçalo"


def test_patch_account_does_not_modify_other_users(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "display_name": "Updated Gonçalo",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 200

    with Session(engine) as session:
        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert other_user is not None
        assert other_user.display_name == "Another User"
        assert other_user.email == "another@example.com"


def test_updated_username_and_email_can_be_used_for_login(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        BASE_URL,
        json={
            "username": "updated_user",
            "email": "updated@example.com",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 200

    # End the existing Web session.
    logout_response = client.post(
        "/api/v1/auth/logout",
        headers=ORIGIN,
    )

    assert logout_response.status_code == 204

    # The new username must work.
    username_login = client.post(
        "/api/v1/auth/login",
        json={
            "login": "updated_user",
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert username_login.status_code == 200

    # The updated email must also work.
    email_login = client.post(
        "/api/v1/auth/login",
        json={
            "login": "updated@example.com",
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert email_login.status_code == 200


def test_empty_patch_preserves_account(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    before = client.get(BASE_URL)

    response = client.patch(
        BASE_URL,
        json={},
        headers=ORIGIN,
    )

    assert response.status_code == 200
    assert response.json() == before.json()


def test_web_password_change_preserves_current_session(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 204, response.text
    assert response.content == b""
    assert response.headers["cache-control"] == "no-store"

    # The current Web session remains authenticated.
    me_response = client.get("/api/v1/auth/me")

    assert me_response.status_code == 200
    assert me_response.json()["username"] == "goncalo"


def test_mobile_password_change_preserves_current_session(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    headers = login_mobile(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
        headers=headers,
    )

    assert response.status_code == 204, response.text

    # The existing access token remains valid for the current session.
    me_response = client.get(
        "/api/v1/auth/mobile/me",
        headers=headers,
    )

    assert me_response.status_code == 200


def test_password_change_rejects_incorrect_current_password(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": "incorrect-password-123",
            "new_password": NEW_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 400

    assert response.json() == {
        "detail": "Current password is incorrect.",
    }

    # The existing session must remain valid.
    assert client.get("/api/v1/auth/me").status_code == 200


def test_password_change_rejects_password_reuse(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 422

    assert response.json()["detail"] == ("New password must differ from the current password.")


@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"current_password": TEST_PASSWORD},
        {"new_password": NEW_PASSWORD},
        {
            "current_password": "",
            "new_password": NEW_PASSWORD,
        },
        {
            "current_password": TEST_PASSWORD,
            "new_password": "short",
        },
        {
            "current_password": TEST_PASSWORD,
            "new_password": "a" * 1025,
        },
        {
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
            "is_admin": True,
        },
    ],
)
def test_password_change_rejects_invalid_payload(
    account_client: tuple[TestClient, Engine],
    payload: dict,
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json=payload,
        headers=ORIGIN,
    )

    assert response.status_code == 422


def test_password_change_requires_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
    )

    assert response.status_code == 401


def test_password_change_rejects_cross_origin_web_request(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
        headers={
            "Origin": "https://evil.example",
        },
    )

    assert response.status_code == 403

    assert response.json()["detail"] == ("Invalid request origin.")

    # A rejected request must not invalidate the current session.
    assert client.get("/api/v1/auth/me").status_code == 200


def test_password_change_updates_login_credentials(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 204

    logout_response = client.post(
        "/api/v1/auth/logout",
        headers=ORIGIN,
    )

    assert logout_response.status_code == 204

    # The previous password must no longer work.
    old_login = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert old_login.status_code == 401

    # The new password must work.
    new_login = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": NEW_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert new_login.status_code == 200


def test_web_password_change_revokes_mobile_session(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    mobile_headers = login_mobile(client)

    login_web(client)

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 204

    assert client.get("/api/v1/auth/me").status_code == 200

    mobile_response = client.get(
        "/api/v1/auth/mobile/me",
        headers=mobile_headers,
    )

    assert mobile_response.status_code == 401


def test_mobile_password_change_revokes_web_session(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    web_credential = client.cookies.get("beenaround_session")

    assert web_credential is not None

    mobile_headers = login_mobile(client)

    # Remove the Web cookie so the Mobile request is authenticated
    # exclusively using its Bearer token.
    client.cookies.clear()

    response = client.post(
        PASSWORD_URL,
        json={
            "current_password": TEST_PASSWORD,
            "new_password": NEW_PASSWORD,
        },
        headers=mobile_headers,
    )

    assert response.status_code == 204, response.text

    # The Mobile session remains valid.
    assert (
        client.get(
            "/api/v1/auth/mobile/me",
            headers=mobile_headers,
        ).status_code
        == 200
    )

    # The previously authenticated Web session must be revoked.
    web_response = client.get(
        "/api/v1/auth/me",
        cookies={
            "beenaround_session": web_credential,
        },
    )

    assert web_response.status_code == 401


def test_get_preferences_requires_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    response = client.get(PREFERENCES_URL)

    assert response.status_code == 401


def test_get_preferences_returns_defaults_without_creating_row(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.get(PREFERENCES_URL)

    assert response.status_code == 200, response.text
    assert response.json() == DEFAULT_PREFERENCES
    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        assert session.query(UserPreferences).count() == 0


def test_get_preferences_with_mobile_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    headers = login_mobile(client)

    response = client.get(
        PREFERENCES_URL,
        headers=headers,
    )

    assert response.status_code == 200, response.text
    assert response.json() == DEFAULT_PREFERENCES


def test_patch_preferences_creates_persisted_preferences(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.patch(
        PREFERENCES_URL,
        json={
            "appearance": "light",
            "distance_unit": "mi",
        },
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text

    assert response.json() == {
        "appearance": "light",
        "language": "en",
        "distance_unit": "mi",
        "country_counting_system": "un195",
    }

    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None

        preferences = session.get(UserPreferences, user.id)

        assert preferences is not None
        assert preferences.appearance.value == "light"
        assert preferences.distance_unit.value == "mi"


def test_patch_preferences_preserves_omitted_fields(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    first = client.patch(
        PREFERENCES_URL,
        json={
            "appearance": "light",
            "distance_unit": "mi",
        },
        headers=ORIGIN,
    )

    assert first.status_code == 200

    second = client.patch(
        PREFERENCES_URL,
        json={"appearance": "system"},
        headers=ORIGIN,
    )

    assert second.status_code == 200

    assert second.json() == {
        "appearance": "system",
        "language": "en",
        "distance_unit": "mi",
        "country_counting_system": "un195",
    }

    get_response = client.get(PREFERENCES_URL)

    assert get_response.status_code == 200
    assert get_response.json() == second.json()


def test_empty_preferences_patch_does_not_create_row(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.patch(
        PREFERENCES_URL,
        json={},
        headers=ORIGIN,
    )

    assert response.status_code == 200
    assert response.json() == DEFAULT_PREFERENCES

    with Session(engine) as session:
        assert session.query(UserPreferences).count() == 0


def test_patch_preferences_with_mobile_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    headers = login_mobile(client)

    response = client.patch(
        PREFERENCES_URL,
        json={"distance_unit": "mi"},
        headers=headers,
    )

    assert response.status_code == 200, response.text

    assert response.json() == {
        "appearance": "dark",
        "language": "en",
        "distance_unit": "mi",
        "country_counting_system": "un195",
    }

    get_response = client.get(
        PREFERENCES_URL,
        headers=headers,
    )

    assert get_response.status_code == 200
    assert get_response.json() == response.json()


@pytest.mark.parametrize(
    "payload",
    [
        {"appearance": "auto"},
        {"appearance": "invalid"},
        {"language": "pt"},
        {"language": "fr"},
        {"distance_unit": "miles"},
        {"distance_unit": "meters"},
        {"appearance": None},
        {"language": None},
        {"distance_unit": None},
        {"unknown": "value"},
        {"user_id": "another-user"},
        {"country_counting_system": "un_195"},
        {"country_counting_system": "iso249"},
        {"country_counting_system": "unknown"},
        {"country_counting_system": None},
    ],
)
def test_patch_preferences_rejects_invalid_payload(
    account_client: tuple[TestClient, Engine],
    payload: dict,
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        PREFERENCES_URL,
        json=payload,
        headers=ORIGIN,
    )

    assert response.status_code == 422, response.text

    preferences = client.get(PREFERENCES_URL)

    assert preferences.status_code == 200
    assert preferences.json() == DEFAULT_PREFERENCES


def test_patch_preferences_requires_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    response = client.patch(
        PREFERENCES_URL,
        json={"appearance": "light"},
        headers=ORIGIN,
    )

    assert response.status_code == 401


def test_patch_preferences_rejects_cross_origin_web_request(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    response = client.patch(
        PREFERENCES_URL,
        json={"appearance": "light"},
        headers={"Origin": "https://evil.example"},
    )

    assert response.status_code == 403

    assert response.json()["detail"] == "Invalid request origin."

    preferences = client.get(PREFERENCES_URL)

    assert preferences.status_code == 200
    assert preferences.json() == DEFAULT_PREFERENCES


def test_preferences_are_isolated_between_authenticated_users(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    # Authenticate as User A.
    login_web(client, username="goncalo")

    first_update = client.patch(
        PREFERENCES_URL,
        json={
            "appearance": "light",
            "distance_unit": "mi",
            "country_counting_system": "un197",
        },
        headers=ORIGIN,
    )

    assert first_update.status_code == 200

    # End User A's session.
    logout = client.post(
        "/api/v1/auth/logout",
        headers=ORIGIN,
    )

    assert logout.status_code == 204

    # Authenticate as User B.
    login_web(client, username="anotheruser")

    second_preferences = client.get(PREFERENCES_URL)

    assert second_preferences.status_code == 200
    assert second_preferences.json() == DEFAULT_PREFERENCES

    # User B changes their preferences.
    second_update = client.patch(
        PREFERENCES_URL,
        json={
            "appearance": "system",
            "country_counting_system": "all_territories",
        },
        headers=ORIGIN,
    )

    assert second_update.status_code == 200

    assert second_update.json() == {
        "appearance": "system",
        "language": "en",
        "distance_unit": "km",
        "country_counting_system": "all_territories",
    }

    # Return to User A.
    logout = client.post(
        "/api/v1/auth/logout",
        headers=ORIGIN,
    )

    assert logout.status_code == 204

    login_web(client, username="goncalo")

    first_preferences = client.get(PREFERENCES_URL)

    assert first_preferences.status_code == 200

    assert first_preferences.json() == {
        "appearance": "light",
        "language": "en",
        "distance_unit": "mi",
        "country_counting_system": "un197",
    }


@pytest.mark.parametrize(
    "counting_system",
    [
        "un195",
        "un197",
        "all_territories",
    ],
)
def test_patch_country_counting_system(
    account_client: tuple[TestClient, Engine],
    counting_system: str,
) -> None:
    """Authenticated users can persist each counting convention."""

    client, _ = account_client

    login_web(client)

    response = client.patch(
        PREFERENCES_URL,
        json={"country_counting_system": counting_system},
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"

    assert response.json() == {
        **DEFAULT_PREFERENCES,
        "country_counting_system": counting_system,
    }

    persisted = client.get(PREFERENCES_URL)

    assert persisted.status_code == 200
    assert persisted.json() == response.json()


def test_country_counting_patch_preserves_other_preferences(
    account_client: tuple[TestClient, Engine],
) -> None:
    """Updating the counting system does not modify other preferences."""

    client, _ = account_client

    login_web(client)

    first = client.patch(
        PREFERENCES_URL,
        json={
            "appearance": "light",
            "distance_unit": "mi",
        },
        headers=ORIGIN,
    )

    assert first.status_code == 200

    second = client.patch(
        PREFERENCES_URL,
        json={"country_counting_system": "all_territories"},
        headers=ORIGIN,
    )

    assert second.status_code == 200

    assert second.json() == {
        "appearance": "light",
        "language": "en",
        "distance_unit": "mi",
        "country_counting_system": "all_territories",
    }


def test_get_continent_assignments_returns_defaults(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    response = client.get(CONTINENT_ASSIGNMENTS_URL)

    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"

    items = response.json()["items"]

    assert len(items) == 8

    assignments = {item["country_code"]: item for item in items}

    assert assignments["TR"] == {
        "country_code": "TR",
        "country_name": "Türkiye",
        "default_continent": "Asia",
        "effective_continent": "Asia",
        "allowed_continents": ["Asia", "Europe"],
        "is_overridden": False,
    }

    assert all(item["effective_continent"] == item["default_continent"] for item in items)

    assert all(not item["is_overridden"] for item in items)

    with Session(engine) as session:
        assert session.query(UserContinentOverride).count() == 0


def test_get_continent_assignments_requires_authentication(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, _ = continent_client

    response = client.get(CONTINENT_ASSIGNMENTS_URL)

    assert response.status_code == 401


def test_get_continent_assignments_with_mobile_authentication(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, _ = continent_client

    headers = login_mobile(client)

    response = client.get(
        CONTINENT_ASSIGNMENTS_URL,
        headers=headers,
    )

    assert response.status_code == 200
    assert len(response.json()["items"]) == 8


def test_put_continent_assignment_creates_override(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    response = client.put(
        f"{CONTINENT_ASSIGNMENTS_URL}/TR",
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"

    assert response.json() == {
        "country_code": "TR",
        "country_name": "Türkiye",
        "default_continent": "Asia",
        "effective_continent": "Europe",
        "allowed_continents": ["Asia", "Europe"],
        "is_overridden": True,
    }

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None

        override = session.get(
            UserContinentOverride,
            (user.id, "TR"),
        )

        assert override is not None
        assert override.continent == "Europe"

    get_response = client.get(CONTINENT_ASSIGNMENTS_URL)

    assert get_response.status_code == 200

    assignments = {item["country_code"]: item for item in get_response.json()["items"]}

    assert assignments["TR"] == response.json()


def test_put_continent_assignment_is_idempotent(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    first = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    second = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert first.status_code == 200
    assert second.status_code == 200
    assert first.json() == second.json()

    with Session(engine) as session:
        overrides = session.query(UserContinentOverride).all()

        assert len(overrides) == 1
        assert overrides[0].continent == "Europe"


def test_put_default_continent_removes_override(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    first = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert first.status_code == 200

    second = client.put(
        url,
        json={"continent": "Asia"},
        headers=ORIGIN,
    )

    assert second.status_code == 200

    assert second.json()["default_continent"] == "Asia"
    assert second.json()["effective_continent"] == "Asia"
    assert second.json()["is_overridden"] is False

    with Session(engine) as session:
        assert session.query(UserContinentOverride).count() == 0


def test_delete_continent_assignment_restores_default(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    created = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert created.status_code == 200

    response = client.delete(
        url,
        headers=ORIGIN,
    )

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"

    assert response.json() == {
        "country_code": "TR",
        "country_name": "Türkiye",
        "default_continent": "Asia",
        "effective_continent": "Asia",
        "allowed_continents": ["Asia", "Europe"],
        "is_overridden": False,
    }

    with Session(engine) as session:
        assert session.query(UserContinentOverride).count() == 0


def test_delete_continent_assignment_is_idempotent(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, _ = continent_client

    login_web(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    first = client.delete(url, headers=ORIGIN)
    second = client.delete(url, headers=ORIGIN)

    assert first.status_code == 200
    assert second.status_code == 200

    assert first.json() == second.json()
    assert second.json()["is_overridden"] is False


@pytest.mark.parametrize(
    "payload",
    [
        {"continent": "Oceania"},
        {"continent": "Africa"},
        {"continent": "europe"},
        {"continent": ""},
        {"continent": None},
        {"continent": 123},
        {"continent": "Europe", "user_id": "another-user"},
        {},
    ],
)
def test_put_continent_assignment_rejects_invalid_payload(
    continent_client: tuple[TestClient, Engine],
    payload: dict,
) -> None:
    client, engine = continent_client

    login_web(client)

    response = client.put(
        f"{CONTINENT_ASSIGNMENTS_URL}/TR",
        json=payload,
        headers=ORIGIN,
    )

    assert response.status_code == 422, response.text

    with Session(engine) as session:
        assert session.query(UserContinentOverride).count() == 0


@pytest.mark.parametrize(
    "country_code",
    ["PT", "US", "ZZ", "tr"],
)
def test_continent_assignment_rejects_non_configurable_country(
    continent_client: tuple[TestClient, Engine],
    country_code: str,
) -> None:
    client, _ = continent_client

    login_web(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/{country_code}"

    put_response = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert put_response.status_code == 404

    delete_response = client.delete(
        url,
        headers=ORIGIN,
    )

    assert delete_response.status_code == 404


def test_continent_assignment_writes_require_authentication(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, _ = continent_client

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    put_response = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    delete_response = client.delete(
        url,
        headers=ORIGIN,
    )

    assert put_response.status_code == 401
    assert delete_response.status_code == 401


def test_continent_assignment_writes_reject_cross_origin(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    invalid_origin = {"Origin": "https://evil.example"}

    put_response = client.put(
        url,
        json={"continent": "Europe"},
        headers=invalid_origin,
    )

    delete_response = client.delete(
        url,
        headers=invalid_origin,
    )

    assert put_response.status_code == 403
    assert delete_response.status_code == 403

    with Session(engine) as session:
        assert session.query(UserContinentOverride).count() == 0


def test_continent_assignment_writes_support_mobile_authentication(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, _ = continent_client

    headers = login_mobile(client)

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    updated = client.put(
        url,
        json={"continent": "Europe"},
        headers=headers,
    )

    assert updated.status_code == 200, updated.text
    assert updated.json()["effective_continent"] == "Europe"

    restored = client.delete(
        url,
        headers=headers,
    )

    assert restored.status_code == 200, restored.text
    assert restored.json()["effective_continent"] == "Asia"


def test_continent_assignments_are_isolated_between_users(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, _ = continent_client

    url = f"{CONTINENT_ASSIGNMENTS_URL}/TR"

    # User A assigns Türkiye to Europe.
    login_web(client, username="goncalo")

    first_update = client.put(
        url,
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert first_update.status_code == 200

    logout = client.post(
        "/api/v1/auth/logout",
        headers=ORIGIN,
    )

    assert logout.status_code == 204

    # User B initially sees the catalog default.
    login_web(client, username="anotheruser")

    second_get = client.get(CONTINENT_ASSIGNMENTS_URL)

    assert second_get.status_code == 200

    second_assignments = {item["country_code"]: item for item in second_get.json()["items"]}

    assert second_assignments["TR"]["effective_continent"] == "Asia"
    assert second_assignments["TR"]["is_overridden"] is False

    # User B cannot remove User A's override.
    reset = client.delete(url, headers=ORIGIN)

    assert reset.status_code == 200

    logout = client.post(
        "/api/v1/auth/logout",
        headers=ORIGIN,
    )

    assert logout.status_code == 204

    # User A still has their original override.
    login_web(client, username="goncalo")

    first_get = client.get(CONTINENT_ASSIGNMENTS_URL)

    assert first_get.status_code == 200

    first_assignments = {item["country_code"]: item for item in first_get.json()["items"]}

    assert first_assignments["TR"]["effective_continent"] == "Europe"
    assert first_assignments["TR"]["is_overridden"] is True


def test_continent_assignment_does_not_modify_global_catalog(
    continent_client: tuple[TestClient, Engine],
) -> None:
    client, engine = continent_client

    login_web(client)

    response = client.put(
        f"{CONTINENT_ASSIGNMENTS_URL}/TR",
        json={"continent": "Europe"},
        headers=ORIGIN,
    )

    assert response.status_code == 200

    with Session(engine) as session:
        country = session.get(Country, "TR")

        assert country is not None
        assert country.continent == "Asia"


def test_personal_export_requires_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    response = client.get(EXPORT_URL)

    assert response.status_code == 401


def test_personal_export_empty_account(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text
    assert response.headers["cache-control"] == "no-store"
    assert response.headers["content-type"].startswith("application/json")
    assert response.headers["x-content-type-options"] == "nosniff"

    document = PersonalExport.model_validate_json(response.content)

    expected_filename = f"beenaround-export-{document.exported_at.date().isoformat()}.json"

    assert response.headers["content-disposition"] == (
        f'attachment; filename="{expected_filename}"'
    )

    assert response.json() == {
        "format": "beenaround.personal-export",
        "schema_version": 1,
        "exported_at": response.json()["exported_at"],
        "reference_data": {
            "countries": [],
            "cities": [],
            "airports": [],
            "airlines": [],
        },
        "data": {
            "country_visits": [],
            "city_visits": [],
            "flights": [],
            "trips": [],
            "residences": [],
            "wishlist_entries": [],
            "trip_associations": {
                "country_visits": [],
                "city_visits": [],
                "flights": [],
            },
            "preferences": DEFAULT_PREFERENCES,
            "continent_overrides": [],
        },
    }

    with Session(engine) as session:
        assert session.scalars(select(UserPreferences)).all() == []


def test_personal_export_with_mobile_authentication(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    headers = login_mobile(client)

    response = client.get(
        EXPORT_URL,
        headers=headers,
    )

    assert response.status_code == 200, response.text

    document = PersonalExport.model_validate_json(response.content)

    assert document.format == "beenaround.personal-export"
    assert document.schema_version == 1


def test_personal_export_preserves_only_current_user_preferences(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert user is not None
        assert other_user is not None

        session.add_all(
            [
                UserPreferences(
                    user_id=user.id,
                    appearance="light",
                    language="en",
                    distance_unit="mi",
                    country_counting_system="un197",
                ),
                UserPreferences(
                    user_id=other_user.id,
                    appearance="system",
                    language="en",
                    distance_unit="km",
                    country_counting_system="all_territories",
                ),
            ]
        )

        session.commit()

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    assert response.json()["data"]["preferences"] == {
        "appearance": "light",
        "language": "en",
        "distance_unit": "mi",
        "country_counting_system": "un197",
    }


@pytest.fixture
def populated_export_client(
    account_client: tuple[TestClient, Engine],
) -> tuple[TestClient, Engine, dict[str, str]]:
    """Create personal travel histories with shared and private references."""

    client, engine = account_client

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert user is not None
        assert other_user is not None

        # An administrator must still export only their own data.
        user.is_admin = True

        session.add_all(
            [
                Country(
                    code="PT",
                    name="Portugal",
                    alpha3_code="PRT",
                    continent="EU",
                ),
                Country(
                    code="ES",
                    name="Spain",
                    alpha3_code="ESP",
                    continent="EU",
                ),
                Country(
                    code="TR",
                    name="Türkiye",
                    alpha3_code="TUR",
                    continent="AS",
                ),
                Country(
                    code="JP",
                    name="Japan",
                    alpha3_code="JPN",
                    continent="AS",
                ),
                Country(
                    code="FR",
                    name="France",
                    alpha3_code="FRA",
                    continent="EU",
                ),
            ]
        )

        session.flush()

        session.add_all(
            [
                City(
                    id=2267057,
                    country_code="PT",
                    name="Lisbon",
                    ascii_name="Lisbon",
                    latitude=38.71667,
                    longitude=-9.13333,
                    population=517802,
                    feature_code="PPLC",
                ),
                City(
                    id=3117735,
                    country_code="ES",
                    name="Madrid",
                    ascii_name="Madrid",
                    latitude=40.4165,
                    longitude=-3.70256,
                    feature_code="PPLC",
                ),
                City(
                    id=1850147,
                    country_code="JP",
                    name="Tokyo",
                    ascii_name="Tokyo",
                    latitude=35.6895,
                    longitude=139.69171,
                    feature_code="PPLC",
                ),
                Airport(
                    id=100,
                    ident="LPPT",
                    iata_code="LIS",
                    icao_code="LPPT",
                    name="Lisbon Airport",
                    country_code="PT",
                    source_country_code="PT",
                    latitude=38.7742,
                    longitude=-9.1342,
                    timezone_id="Europe/Lisbon",
                    type="large_airport",
                    scheduled_service=True,
                ),
                Airport(
                    id=200,
                    ident="LEMD",
                    iata_code="MAD",
                    icao_code="LEMD",
                    name="Madrid Airport",
                    country_code="ES",
                    source_country_code="ES",
                    latitude=40.4983,
                    longitude=-3.5676,
                    timezone_id="Europe/Madrid",
                    type="large_airport",
                    scheduled_service=True,
                ),
                Airport(
                    id=300,
                    ident="RJTT",
                    iata_code="HND",
                    icao_code="RJTT",
                    name="Tokyo Haneda Airport",
                    country_code="JP",
                    source_country_code="JP",
                    type="large_airport",
                    scheduled_service=True,
                ),
                Airline(
                    id=10,
                    name="TAP Air Portugal",
                    iata_code="TP",
                    icao_code="TAP",
                    callsign="AIR PORTUGAL",
                    country_name="Portugal",
                    source_key="test-tap",
                ),
                Airline(
                    id=20,
                    name="Japan Airlines",
                    iata_code="JL",
                    icao_code="JAL",
                    source_key="test-jal",
                ),
            ]
        )

        session.flush()

        country_visit = CountryVisit(
            user_id=user.id,
            country_code="PT",
            started_on=date(2025, 6, 1),
            ended_on=date(2025, 6, 1),
            started_on_precision="month",
            ended_on_precision="month",
        )

        other_country_visit = CountryVisit(
            user_id=other_user.id,
            country_code="JP",
            started_on=date(2024, 1, 1),
            ended_on=date(2024, 1, 1),
            started_on_precision="year",
            ended_on_precision="year",
        )

        trip = Trip(
            user_id=user.id,
            name="Summer in Portugal",
            description="Personal travel notes.",
            started_on=date(2025, 6, 10),
            ended_on=date(2025, 6, 15),
            started_on_precision="day",
            ended_on_precision="day",
        )

        empty_trip = Trip(
            user_id=user.id,
            name="Future adventure",
        )

        other_trip = Trip(
            user_id=other_user.id,
            name="Private foreign trip",
        )

        session.add_all(
            [
                country_visit,
                other_country_visit,
                trip,
                empty_trip,
                other_trip,
            ]
        )

        session.flush()

        city_visit = CityVisit(
            user_id=user.id,
            city_id=2267057,
            country_visit_id=country_visit.id,
            started_on=date(2025, 6, 10),
            ended_on=date(2025, 6, 15),
            started_on_precision="day",
            ended_on_precision="day",
        )

        other_city_visit = CityVisit(
            user_id=other_user.id,
            city_id=1850147,
            country_visit_id=other_country_visit.id,
            started_on=date(2024, 3, 10),
            ended_on=date(2024, 3, 15),
            started_on_precision="day",
            ended_on_precision="day",
        )

        flight = Flight(
            user_id=user.id,
            departure_airport_id=100,
            arrival_airport_id=200,
            airline_id=10,
            flight_number="TP1010",
            departure_on=date(2025, 6, 15),
            departure_time=time(10, 30),
            arrival_on=date(2025, 6, 15),
            arrival_time=time(12, 45),
            status="flown",
            aircraft_type="Airbus A320",
            aircraft_registration="CS-TEST",
            seat="12A",
            cabin_class="economy",
            notes="Window seat.",
        )

        other_flight = Flight(
            user_id=other_user.id,
            departure_airport_id=300,
            arrival_airport_id=100,
            airline_id=20,
            departure_on=date(2024, 3, 15),
            status="flown",
            notes="Private foreign flight.",
        )

        residence = Residence(
            user_id=user.id,
            country_code="PT",
            city_id=2267057,
            started_on=date(2020, 1, 1),
            ended_on=date(2023, 12, 1),
            started_on_precision="month",
            ended_on_precision="month",
            note="Previous residence.",
        )

        other_residence = Residence(
            user_id=other_user.id,
            country_code="JP",
            city_id=1850147,
            started_on=date(2018, 1, 1),
            ended_on=date(2020, 1, 1),
            started_on_precision="month",
            ended_on_precision="month",
        )

        wishlist_entry = WishlistEntry(
            user_id=user.id,
            city_id=3117735,
            note="Explore Madrid.",
        )

        other_wishlist_entry = WishlistEntry(
            user_id=other_user.id,
            country_code="JP",
            note="Private wishlist.",
        )

        session.add_all(
            [
                city_visit,
                other_city_visit,
                flight,
                other_flight,
                residence,
                other_residence,
                wishlist_entry,
                other_wishlist_entry,
            ]
        )

        session.flush()

        session.add_all(
            [
                TripCountryVisit(
                    trip_id=trip.id,
                    country_visit_id=country_visit.id,
                ),
                TripCityVisit(
                    trip_id=trip.id,
                    city_visit_id=city_visit.id,
                ),
                TripFlight(
                    trip_id=trip.id,
                    flight_id=flight.id,
                ),
                TripCountryVisit(
                    trip_id=other_trip.id,
                    country_visit_id=other_country_visit.id,
                ),
                TripCityVisit(
                    trip_id=other_trip.id,
                    city_visit_id=other_city_visit.id,
                ),
                TripFlight(
                    trip_id=other_trip.id,
                    flight_id=other_flight.id,
                ),
                UserContinentOverride(
                    user_id=user.id,
                    country_code="TR",
                    continent="Europe",
                ),
                UserContinentOverride(
                    user_id=other_user.id,
                    country_code="TR",
                    continent="Asia",
                ),
            ]
        )

        ids = {
            "country_visit": str(country_visit.id),
            "city_visit": str(city_visit.id),
            "flight": str(flight.id),
            "trip": str(trip.id),
            "empty_trip": str(empty_trip.id),
            "residence": str(residence.id),
            "wishlist_entry": str(wishlist_entry.id),
            "other_country_visit": str(other_country_visit.id),
            "other_city_visit": str(other_city_visit.id),
            "other_flight": str(other_flight.id),
            "other_trip": str(other_trip.id),
            "other_residence": str(other_residence.id),
            "other_wishlist_entry": str(other_wishlist_entry.id),
        }

        session.commit()

    return client, engine, ids


def test_personal_export_complete_history(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    client, _, ids = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    document = PersonalExport.model_validate_json(response.content)

    body = response.json()
    data = body["data"]
    references = body["reference_data"]

    # Every personal record category is preserved.

    expected_records = {
        "country_visits": {ids["country_visit"]},
        "city_visits": {ids["city_visit"]},
        "flights": {ids["flight"]},
        "trips": {ids["trip"], ids["empty_trip"]},
        "residences": {ids["residence"]},
        "wishlist_entries": {ids["wishlist_entry"]},
    }

    for collection, expected_ids in expected_records.items():
        records = data[collection]

        assert len(records) == len(expected_ids)
        assert {record["id"] for record in records} == expected_ids

        for record in records:
            assert record["created_at"].endswith("Z")
            assert record["updated_at"].endswith("Z")

    # Original temporal precision is preserved.

    country_visit = data["country_visits"][0]

    assert country_visit["country_code"] == "PT"
    assert country_visit["started_on"] == "2025-06-01"
    assert country_visit["ended_on"] == "2025-06-01"
    assert country_visit["started_on_precision"] == "month"
    assert country_visit["ended_on_precision"] == "month"

    city_visit = data["city_visits"][0]

    assert city_visit["city_id"] == 2267057
    assert city_visit["country_visit_id"] == ids["country_visit"]
    assert city_visit["started_on"] == "2025-06-10"
    assert city_visit["ended_on"] == "2025-06-15"
    assert city_visit["started_on_precision"] == "day"

    # Aviation metadata and local wall-clock times are preserved.

    flight = data["flights"][0]

    assert flight["departure_airport_id"] == 100
    assert flight["arrival_airport_id"] == 200
    assert flight["airline_id"] == 10
    assert flight["airline_name"] is None
    assert flight["flight_number"] == "TP1010"
    assert flight["departure_on"] == "2025-06-15"
    assert flight["departure_time"] == "10:30:00"
    assert flight["arrival_on"] == "2025-06-15"
    assert flight["arrival_time"] == "12:45:00"
    assert flight["status"] == "flown"
    assert flight["aircraft_type"] == "Airbus A320"
    assert flight["aircraft_registration"] == "CS-TEST"
    assert flight["seat"] == "12A"
    assert flight["cabin_class"] == "economy"
    assert flight["notes"] == "Window seat."

    # Trips remain independent records.

    trips = {trip["id"]: trip for trip in data["trips"]}

    assert trips[ids["trip"]]["name"] == "Summer in Portugal"

    empty_trip = trips[ids["empty_trip"]]

    assert empty_trip["started_on"] is None
    assert empty_trip["ended_on"] is None
    assert empty_trip["started_on_precision"] is None
    assert empty_trip["ended_on_precision"] is None

    # Residences and wishlist entries retain their original fields.

    residence = data["residences"][0]

    assert residence["country_code"] == "PT"
    assert residence["city_id"] == 2267057
    assert residence["started_on"] == "2020-01-01"
    assert residence["ended_on"] == "2023-12-01"
    assert residence["started_on_precision"] == "month"
    assert residence["note"] == "Previous residence."

    wishlist_entry = data["wishlist_entries"][0]

    assert wishlist_entry["city_id"] == 3117735
    assert wishlist_entry["note"] == "Explore Madrid."

    # Associations reference the exported personal records.

    assert data["trip_associations"] == {
        "country_visits": [
            {
                "trip_id": ids["trip"],
                "country_visit_id": ids["country_visit"],
            },
        ],
        "city_visits": [
            {
                "trip_id": ids["trip"],
                "city_visit_id": ids["city_visit"],
            },
        ],
        "flights": [
            {
                "trip_id": ids["trip"],
                "flight_id": ids["flight"],
            },
        ],
    }

    assert data["continent_overrides"] == [
        {
            "country_code": "TR",
            "continent": "Europe",
        },
    ]

    # Only the required catalog subset is included.

    assert [country["code"] for country in references["countries"]] == ["ES", "PT", "TR"]

    assert {city["id"] for city in references["cities"]} == {2267057, 3117735}

    assert [airport["id"] for airport in references["airports"]] == [100, 200]

    assert [airline["id"] for airline in references["airlines"]] == [10]

    assert references["airlines"][0]["source_key"] == "test-tap"
    assert references["airports"][0]["timezone_id"] == "Europe/Lisbon"

    # Account, authentication and administrative fields are excluded.

    forbidden_keys = {
        "user_id",
        "username",
        "email",
        "display_name",
        "password_hash",
        "credential_hash",
        "is_admin",
        "is_active",
        "auth_sessions",
        "access_token",
        "refresh_token",
        "instance_settings",
    }

    def assert_no_sensitive_fields(value: object) -> None:
        if isinstance(value, dict):
            assert forbidden_keys.isdisjoint(value.keys())

            for child in value.values():
                assert_no_sensitive_fields(child)

        elif isinstance(value, list):
            for child in value:
                assert_no_sensitive_fields(child)

    assert_no_sensitive_fields(body)

    for name, record_id in ids.items():
        if name.startswith("other_"):
            assert record_id not in response.text

    # The generated document can be parsed using the versioned contract.

    assert document.model_dump(mode="json") == body


def test_personal_export_rejects_cross_user_association(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    client, engine, ids = populated_export_client

    # Simulate an inconsistent relationship bypassing application rules.
    # Both users own records with the same portable identity.

    with Session(engine) as session:
        country_visit = session.get(
            CountryVisit,
            UUID(ids["country_visit"]),
        )

        other_country_visit = session.get(
            CountryVisit,
            UUID(ids["other_country_visit"]),
        )

        assert country_visit is not None
        assert other_country_visit is not None

        other_country_visit.portable_id = country_visit.portable_id

        session.add(
            TripCountryVisit(
                trip_id=UUID(ids["trip"]),
                country_visit_id=UUID(ids["other_country_visit"]),
            )
        )

        session.commit()

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 500
    assert response.headers["cache-control"] == "no-store"
    assert "content-disposition" not in response.headers

    assert response.json() == {
        "detail": "Personal export could not be generated.",
    }

    assert ids["other_country_visit"] not in response.text


def test_personal_export_uses_portable_identities(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    """Export portable identities without exposing internal record IDs."""

    client, engine, ids = populated_export_client

    record_models = {
        "country_visit": CountryVisit,
        "city_visit": CityVisit,
        "flight": Flight,
        "trip": Trip,
        "empty_trip": Trip,
        "residence": Residence,
        "wishlist_entry": WishlistEntry,
    }

    portable_ids = {name: str(uuid4()) for name in record_models}

    # Simulate records imported from another BeenAround instance.

    with Session(engine) as session:
        for name, model in record_models.items():
            record = session.get(model, UUID(ids[name]))

            assert record is not None

            record.portable_id = UUID(portable_ids[name])

        session.commit()

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    document = PersonalExport.model_validate_json(response.content)

    assert document.schema_version == 1

    data = response.json()["data"]

    expected_records = {
        "country_visits": {portable_ids["country_visit"]},
        "city_visits": {portable_ids["city_visit"]},
        "flights": {portable_ids["flight"]},
        "trips": {
            portable_ids["trip"],
            portable_ids["empty_trip"],
        },
        "residences": {portable_ids["residence"]},
        "wishlist_entries": {portable_ids["wishlist_entry"]},
    }

    for collection, expected_ids in expected_records.items():
        records = data[collection]

        assert len(records) == len(expected_ids)
        assert {record["id"] for record in records} == expected_ids

    # City-to-country visit relationships use portable identities.

    assert data["city_visits"][0]["country_visit_id"] == (portable_ids["country_visit"])

    # Both endpoints of every trip association are translated.

    assert data["trip_associations"] == {
        "country_visits": [
            {
                "trip_id": portable_ids["trip"],
                "country_visit_id": portable_ids["country_visit"],
            },
        ],
        "city_visits": [
            {
                "trip_id": portable_ids["trip"],
                "city_visit_id": portable_ids["city_visit"],
            },
        ],
        "flights": [
            {
                "trip_id": portable_ids["trip"],
                "flight_id": portable_ids["flight"],
            },
        ],
    }

    # Internal identities and other users' records are never exported.

    for internal_id in ids.values():
        assert internal_id not in response.text

    # Exporting again preserves the same portable identities and data.

    repeated_response = client.get(EXPORT_URL)

    assert repeated_response.status_code == 200
    assert repeated_response.json()["data"] == data
    assert repeated_response.json()["reference_data"] == (response.json()["reference_data"])


def test_personal_import_accepts_native_export(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    """A native personal export must be accepted by the import pipeline."""

    client, _, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    document = parse_personal_import(response.content)

    validate_personal_import(document)

    assert document == PersonalExport.model_validate_json(
        response.content,
    )


@pytest.mark.parametrize(
    ("scenario", "expected_error"),
    [
        (
            "duplicate_record",
            "Duplicate identity in country visits.",
        ),
        (
            "missing_reference",
            "Missing city reference for a city visit.",
        ),
        (
            "non_canonical_date",
            "Non-canonical record in country visits",
        ),
        (
            "invalid_association",
            "Invalid trip flight association.",
        ),
        (
            "invalid_flight_status",
            "Invalid record in flights",
        ),
        (
            "duplicate_wishlist_destination",
            "Duplicate identity in wishlist destinations.",
        ),
    ],
)
def test_personal_import_rejects_invalid_document(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
    scenario: str,
    expected_error: str,
) -> None:
    """Reject inconsistent native documents before import planning."""

    client, _, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    payload = response.json()
    data = payload["data"]

    if scenario == "duplicate_record":
        data["country_visits"].append(data["country_visits"][0].copy())

    elif scenario == "missing_reference":
        data["city_visits"][0]["city_id"] = 999_999_999

    elif scenario == "non_canonical_date":
        visit = data["country_visits"][0]

        visit["started_on"] = "2000-01-15"
        visit["started_on_precision"] = "month"

    elif scenario == "invalid_association":
        data["trip_associations"]["flights"][0]["flight_id"] = str(uuid4())

    elif scenario == "invalid_flight_status":
        data["flights"][0]["status"] = "invalid"

    elif scenario == "duplicate_wishlist_destination":
        duplicate = data["wishlist_entries"][0].copy()
        duplicate["id"] = str(uuid4())

        data["wishlist_entries"].append(duplicate)

    else:
        pytest.fail(f"Unknown test scenario: {scenario}")

    document = parse_personal_import(json.dumps(payload).encode("utf-8"))

    with pytest.raises(
        PersonalImportDocumentError,
        match=expected_error,
    ):
        validate_personal_import(document)


def test_personal_import_resolves_native_catalog_references(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    """Resolve the catalog references of a native personal export."""

    client, engine, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    document = parse_personal_import(response.content)

    validate_personal_import(document)

    with Session(engine) as session:
        resolver = PersonalImportReferenceResolver(
            PersonalImportRepository(session),
        )

        result = resolver.resolve(
            document,
            include_preferences=True,
        )

    assert result.is_resolved
    assert result.issues == ()

    assert result.references.countries == {
        record.code: record.code for record in document.reference_data.countries
    }

    assert result.references.cities == {
        record.id: record.id for record in document.reference_data.cities
    }

    assert result.references.airports == {
        record.id: record.id for record in document.reference_data.airports
    }

    assert result.references.airlines == {
        record.id: record.id for record in document.reference_data.airlines
    }


def test_personal_import_resolves_different_airline_ids(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    """Airline resolution must not depend on source database IDs."""

    client, engine, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    payload = response.json()

    airline = payload["reference_data"]["airlines"][0]

    local_id = airline["id"]
    source_id = 999_999_999

    airline["id"] = source_id

    for flight in payload["data"]["flights"]:
        if flight["airline_id"] == local_id:
            flight["airline_id"] = source_id

    document = parse_personal_import(
        json.dumps(payload).encode("utf-8"),
    )

    validate_personal_import(document)

    with Session(engine) as session:
        resolver = PersonalImportReferenceResolver(
            PersonalImportRepository(session),
        )

        result = resolver.resolve(document)

    assert result.is_resolved
    assert result.references.airlines[source_id] == local_id
    assert local_id not in result.references.airlines


def test_personal_import_rejects_incompatible_catalog_identity(
    populated_export_client: tuple[
        TestClient,
        Engine,
        dict[str, str],
    ],
) -> None:
    """A matching catalog ID alone must not establish identity."""

    client, engine, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200, response.text

    payload = response.json()

    airport = payload["reference_data"]["airports"][0]

    airport_id = airport["id"]
    airport["ident"] = "IMPORT-TEST-MISMATCH"

    document = parse_personal_import(
        json.dumps(payload).encode("utf-8"),
    )

    validate_personal_import(document)

    with Session(engine) as session:
        resolver = PersonalImportReferenceResolver(
            PersonalImportRepository(session),
        )

        result = resolver.resolve(document)

    assert not result.is_resolved

    assert (
        CatalogResolutionIssue(
            kind=CatalogReferenceKind.AIRPORT,
            source_id=airport_id,
            code=CatalogResolutionIssueCode.IDENTITY_MISMATCH,
        )
        in result.issues
    )

    assert airport_id not in result.references.airports


def test_personal_import_plans_new_history(
    populated_export_client,
) -> None:
    """Plan a complete import into an empty personal history."""

    client, engine, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200

    document = parse_personal_import(response.content)

    validate_personal_import(document)

    with Session(engine) as session:
        resolution = PersonalImportReferenceResolver(
            PersonalImportRepository(session),
        ).resolve(
            document,
            include_preferences=True,
        )

    assert resolution.is_resolved

    source = remap_personal_import(
        document.data,
        resolution,
        include_preferences=True,
    )

    existing = source.model_copy(
        update={
            "country_visits": [],
            "city_visits": [],
            "flights": [],
            "trips": [],
            "residences": [],
            "wishlist_entries": [],
            "trip_associations": source.trip_associations.model_copy(
                update={
                    "country_visits": [],
                    "city_visits": [],
                    "flights": [],
                },
            ),
            "continent_overrides": [],
        },
    )

    plan = build_personal_import_plan(
        source,
        existing,
        include_preferences=True,
    )

    assert plan.can_import
    assert plan.has_changes

    assert plan.new_record_count == sum(
        (
            len(source.country_visits),
            len(source.city_visits),
            len(source.flights),
            len(source.trips),
            len(source.residences),
            len(source.wishlist_entries),
        )
    )

    assert plan.unchanged_record_count == 0

    assert plan.new_associations == source.trip_associations

    assert plan.conflicts == ()


def test_personal_import_plans_equivalent_history_as_unchanged(
    populated_export_client,
) -> None:
    """Reimporting equivalent portable records must be a no-op."""

    client, _, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200

    document = parse_personal_import(response.content)

    source = document.data

    plan = build_personal_import_plan(
        source,
        source,
        include_preferences=True,
    )

    assert plan.can_import
    assert not plan.has_changes

    assert plan.new_record_count == 0
    assert plan.new_association_count == 0

    assert plan.unchanged_record_count == sum(
        (
            len(source.country_visits),
            len(source.city_visits),
            len(source.flights),
            len(source.trips),
            len(source.residences),
            len(source.wishlist_entries),
        )
    )

    assert plan.conflicts == ()
    assert plan.warnings == ()


def test_personal_import_detects_portable_identity_conflict(
    populated_export_client,
) -> None:
    """Different content under the same portable ID blocks import."""

    client, _, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200

    document = parse_personal_import(response.content)

    existing = document.data

    trip = existing.trips[0]

    modified_trip = trip.model_copy(
        update={
            "name": f"{trip.name} - modified",
        },
    )

    source = existing.model_copy(
        update={
            "trips": [
                modified_trip,
                *existing.trips[1:],
            ],
        },
    )

    plan = build_personal_import_plan(
        source,
        existing,
    )

    assert not plan.can_import

    assert len(plan.conflicts) == 1

    conflict = plan.conflicts[0]

    assert conflict.kind == PersonalImportRecordKind.TRIP
    assert conflict.source_id == trip.id
    assert conflict.existing_id == trip.id

    assert conflict.code == PersonalImportConflictCode.RECORD_CONTENT_MISMATCH


def test_personal_import_preserves_natural_wishlist_identity(
    populated_export_client,
) -> None:
    """Equivalent wishlist destinations must not be duplicated."""

    client, _, _ = populated_export_client

    login_web(client)

    response = client.get(EXPORT_URL)

    assert response.status_code == 200

    document = parse_personal_import(response.content)

    existing = document.data

    entry = existing.wishlist_entries[0]

    imported_entry = entry.model_copy(
        update={
            "id": uuid4(),
        },
    )

    source = existing.model_copy(
        update={
            "wishlist_entries": [
                imported_entry,
                *existing.wishlist_entries[1:],
            ],
        },
    )

    plan = build_personal_import_plan(
        source,
        existing,
    )

    assert plan.can_import
    assert not plan.has_changes

    assert plan.wishlist_entries.new_count == 0

    assert imported_entry.id in plan.wishlist_entries.unchanged


def test_personal_import_restores_history_across_accounts(
    populated_export_client,
) -> None:
    """Restore portable history without replacing existing user data."""

    client, engine, _ = populated_export_client

    login_web(client)

    source_response = client.get(EXPORT_URL)

    assert source_response.status_code == 200

    content = source_response.content
    source = source_response.json()["data"]

    # Use a destination account without independent residences,
    # allowing the complete source history to be restored.
    with Session(engine) as session:
        destination_user = session.scalar(
            select(User).where(
                User.username == "anotheruser",
            )
        )

        assert destination_user is not None

        residences = session.scalars(
            select(Residence).where(
                Residence.user_id == destination_user.id,
            )
        ).all()

        for residence in residences:
            session.delete(residence)

        session.commit()

    client.cookies.clear()

    login_web(
        client,
        username="anotheruser",
    )

    before = _export_personal_data(client)

    preview_response = _preview_personal_import(
        client,
        content,
        include_preferences=True,
    )

    assert preview_response.status_code == 200, preview_response.text

    preview = preview_response.json()

    assert preview["can_import"]
    assert preview["has_changes"]
    assert preview["preview_token"]
    assert preview["catalog_issues"] == []
    assert preview["conflicts"] == []

    # Preview must not modify the destination account.
    assert _export_personal_data(client) == before

    response = _confirm_personal_import(
        client,
        content,
        preview_token=preview["preview_token"],
        include_preferences=True,
    )

    assert response.status_code == 200, response.text
    assert response.json()["summary"] == preview["summary"]

    after = _export_personal_data(client)

    for collection in IMPORT_RECORD_COLLECTIONS:
        expected = {record["id"]: record for record in before[collection]}

        expected.update({record["id"]: record for record in source[collection]})

        actual = {record["id"]: record for record in after[collection]}

        assert actual == expected, collection

    for collection in (
        "country_visits",
        "city_visits",
        "flights",
    ):
        expected = {
            tuple(sorted(record.items()))
            for record in (
                before["trip_associations"][collection] + source["trip_associations"][collection]
            )
        }

        actual = {
            tuple(sorted(record.items())) for record in after["trip_associations"][collection]
        }

        assert actual == expected, collection

    assert after["preferences"] == source["preferences"]

    expected_overrides = {
        record["country_code"]: record["continent"] for record in before["continent_overrides"]
    }

    expected_overrides.update(
        {record["country_code"]: record["continent"] for record in source["continent_overrides"]}
    )

    assert {
        record["country_code"]: record["continent"] for record in after["continent_overrides"]
    } == expected_overrides

    # Reimporting the same document must be a no-op.
    repeated_response = _preview_personal_import(
        client,
        content,
        include_preferences=True,
    )

    assert repeated_response.status_code == 200

    repeated = repeated_response.json()

    assert repeated["can_import"]
    assert not repeated["has_changes"]
    assert repeated["summary"]["new_records"] == 0
    assert repeated["summary"]["new_associations"] == 0
    assert repeated["summary"]["conflicting_records"] == 0

    repeated_confirmation = _confirm_personal_import(
        client,
        content,
        preview_token=repeated["preview_token"],
        include_preferences=True,
    )

    assert repeated_confirmation.status_code == 200

    assert _export_personal_data(client) == after

    # The source account must remain completely unchanged.
    client.cookies.clear()

    login_web(client)

    assert _export_personal_data(client) == source


def test_personal_import_rejects_stale_preview(
    populated_export_client,
) -> None:
    """Reject confirmation after the destination history changes."""

    client, engine, _ = populated_export_client

    login_web(client)

    source_response = client.get(EXPORT_URL)

    assert source_response.status_code == 200

    content = source_response.content

    preview_response = _preview_personal_import(
        client,
        content,
    )

    assert preview_response.status_code == 200

    preview = preview_response.json()

    assert preview["can_import"]

    # Add an unrelated trip after the preview.
    with Session(engine) as session:
        user = session.scalar(
            select(User).where(
                User.username == "goncalo",
            )
        )

        assert user is not None

        session.add(
            Trip(
                user_id=user.id,
                name="Created after import preview",
            )
        )

        session.commit()

    before_confirmation = _export_personal_data(client)

    response = _confirm_personal_import(
        client,
        content,
        preview_token=preview["preview_token"],
    )

    assert response.status_code == 409, response.text

    assert response.json()["detail"]["code"] == "stale_preview"

    assert _export_personal_data(client) == before_confirmation


def test_personal_import_rolls_back_all_changes(
    populated_export_client,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Rollback every imported record if persistence fails."""

    client, _, _ = populated_export_client

    login_web(client)

    source_response = client.get(EXPORT_URL)

    assert source_response.status_code == 200

    payload = source_response.json()

    # Introduce a new portable trip without changing existing records.
    new_trip = {
        **payload["data"]["trips"][0],
        "id": str(uuid4()),
        "name": "Import rollback test",
    }

    payload["data"]["trips"].append(new_trip)

    content = json.dumps(payload).encode("utf-8")

    before = _export_personal_data(client)

    preview_response = _preview_personal_import(
        client,
        content,
    )

    assert preview_response.status_code == 200

    preview = preview_response.json()

    assert preview["can_import"]
    assert preview["summary"]["new_records"] == 1

    original_persist_plan = PersonalImportRepository.persist_plan

    def failing_persist_plan(
        self: PersonalImportRepository,
        *,
        user_id,
        plan: PersonalImportPlan,
    ) -> None:
        original_persist_plan(
            self,
            user_id=user_id,
            plan=plan,
        )

        raise PersonalImportIntegrityError("Simulated import persistence failure.")

    monkeypatch.setattr(
        PersonalImportRepository,
        "persist_plan",
        failing_persist_plan,
    )

    response = _confirm_personal_import(
        client,
        content,
        preview_token=preview["preview_token"],
    )

    assert response.status_code == 500, response.text

    assert response.json()["detail"] == ("Personal import could not be completed.")

    assert _export_personal_data(client) == before


def test_personal_import_blocks_independent_residence_overlap(
    populated_export_client,
) -> None:
    """Reject a new residence overlapping independent local history."""

    client, _, _ = populated_export_client

    login_web(client)

    source_response = client.get(EXPORT_URL)

    assert source_response.status_code == 200

    payload = source_response.json()

    residence = payload["data"]["residences"][0]

    imported_residence = {
        **residence,
        "id": str(uuid4()),
    }

    # The source document contains only the new residence.
    # The original residence remains an independent local record.
    payload["data"]["residences"] = [
        imported_residence,
    ]

    content = json.dumps(payload).encode("utf-8")

    before = _export_personal_data(client)

    response = _preview_personal_import(
        client,
        content,
    )

    assert response.status_code == 200, response.text

    preview = response.json()

    assert not preview["can_import"]
    assert preview["preview_token"] is None

    assert any(
        conflict["kind"] == "residence"
        and conflict["code"] == "residence_overlap"
        and conflict["source_id"] == imported_residence["id"]
        for conflict in preview["conflicts"]
    )

    assert _export_personal_data(client) == before


def test_personal_import_requires_authentication_and_csrf(
    account_client,
) -> None:
    """Protect import endpoints with authentication and Web CSRF."""

    client, _ = account_client

    content = b"{}"

    unauthenticated_preview = _preview_personal_import(
        client,
        content,
    )

    assert unauthenticated_preview.status_code == 401

    unauthenticated_confirmation = _confirm_personal_import(
        client,
        content,
        preview_token="a" * 64,
    )

    assert unauthenticated_confirmation.status_code == 401

    login_web(client)

    missing_origin = client.post(
        IMPORT_PREVIEW_URL,
        content=content,
        headers={
            "Content-Type": "application/json",
        },
    )

    assert missing_origin.status_code == 403

    missing_confirmation_origin = client.post(
        IMPORT_URL,
        content=content,
        headers={
            "Content-Type": "application/json",
            IMPORT_PREVIEW_TOKEN_HEADER: "a" * 64,
        },
    )

    assert missing_confirmation_origin.status_code == 403


def test_account_deletion_removes_owned_data_and_preserves_other_users(
    populated_export_client: tuple[TestClient, Engine, dict[str, str]],
) -> None:
    client, engine, ids = populated_export_client

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))
        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert user is not None
        assert other_user is not None

        user_id = user.id
        other_user_id = other_user.id

        # Preserve an active administrator after account deletion.
        other_user.is_admin = True

        for owner_id in (user_id, other_user_id):
            if session.get(UserPreferences, owner_id) is None:
                session.add(UserPreferences(user_id=owner_id))

        session.commit()

    mobile_headers = login_mobile(client)
    other_mobile_headers = login_mobile(client, "anotheruser")
    login_web(client)

    other_export_before = client.get(
        EXPORT_URL,
        headers=other_mobile_headers,
    )

    assert other_export_before.status_code == 200

    with Session(engine) as session:
        catalog_snapshot = {
            model: set(session.scalars(select(model.id))) for model in (City, Airport, Airline)
        }
        country_codes = set(session.scalars(select(Country.code)))

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={"current_password": TEST_PASSWORD},
        headers=ORIGIN,
    )

    assert response.status_code == 204, response.text
    assert response.content == b""
    assert response.headers["Cache-Control"] == "no-store"
    assert WEB_SESSION_COOKIE not in client.cookies

    with Session(engine) as session:
        assert session.get(User, user_id) is None
        assert session.get(User, other_user_id) is not None

        owned_models = (
            AuthSession,
            CountryVisit,
            CityVisit,
            Flight,
            Trip,
            Residence,
            WishlistEntry,
            UserPreferences,
            UserContinentOverride,
        )

        for model in owned_models:
            assert session.scalar(select(model).where(model.user_id == user_id).limit(1)) is None, (
                model.__tablename__
            )

        assert (
            session.get(
                TripCountryVisit,
                (
                    UUID(ids["trip"]),
                    UUID(ids["country_visit"]),
                ),
            )
            is None
        )

        assert (
            session.get(
                TripCityVisit,
                (
                    UUID(ids["trip"]),
                    UUID(ids["city_visit"]),
                ),
            )
            is None
        )

        assert (
            session.get(
                TripFlight,
                (
                    UUID(ids["trip"]),
                    UUID(ids["flight"]),
                ),
            )
            is None
        )

        for model, original_ids in catalog_snapshot.items():
            assert set(session.scalars(select(model.id))) == original_ids

        assert set(session.scalars(select(Country.code))) == country_codes

    assert client.get(BASE_URL).status_code == 401

    assert (
        client.get(
            BASE_URL,
            headers=mobile_headers,
        ).status_code
        == 401
    )

    other_export_after = client.get(
        EXPORT_URL,
        headers=other_mobile_headers,
    )

    assert other_export_after.status_code == 200

    before = other_export_before.json()
    after = other_export_after.json()

    assert after["data"] == before["data"]
    assert after["reference_data"] == before["reference_data"]


def test_mobile_account_deletion_invalidates_all_credentials(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    web_credential = client.cookies.get(WEB_SESSION_COOKIE)
    assert web_credential is not None

    client.cookies.clear()

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert login_response.status_code == 200

    credentials = login_response.json()

    headers = {
        "Authorization": f"Bearer {credentials['access_token']}",
    }

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={"current_password": TEST_PASSWORD},
        headers=headers,
    )

    assert response.status_code == 204, response.text
    assert response.content == b""

    assert (
        client.get(
            BASE_URL,
            headers=headers,
        ).status_code
        == 401
    )

    refresh_response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": credentials["refresh_token"],
        },
    )

    assert refresh_response.status_code == 401

    client.cookies.set(
        WEB_SESSION_COOKIE,
        web_credential,
        path="/api/v1",
    )

    assert client.get(BASE_URL).status_code == 401

    with Session(engine) as session:
        assert session.scalar(select(User).where(User.username == "goncalo")) is None

        assert session.scalar(select(User).where(User.username == "anotheruser")) is not None


def test_account_deletion_rejects_incorrect_password(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    login_web(client)

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={"current_password": "incorrect-password"},
        headers=ORIGIN,
    )

    assert response.status_code == 400
    assert response.json()["detail"] == "Current password is incorrect."
    assert response.headers["Cache-Control"] == "no-store"

    assert client.get(BASE_URL).status_code == 200

    with Session(engine) as session:
        assert session.scalar(select(User).where(User.username == "goncalo")) is not None


def test_account_deletion_preserves_last_active_administrator(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, engine = account_client

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))
        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert user is not None
        assert other_user is not None

        user.is_admin = True

        # An inactive administrator must not satisfy the policy.
        other_user.is_admin = True
        other_user.is_active = False

        session.commit()

    login_web(client)

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={"current_password": TEST_PASSWORD},
        headers=ORIGIN,
    )

    assert response.status_code == 409
    assert response.json()["detail"] == ("The last active administrator cannot be deleted.")

    assert client.get(BASE_URL).status_code == 200

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))

        assert user is not None
        assert user.is_active
        assert user.is_admin


def test_account_deletion_requires_authentication_and_csrf(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    payload = {"current_password": TEST_PASSWORD}

    unauthenticated = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json=payload,
        headers=ORIGIN,
    )

    assert unauthenticated.status_code == 401

    login_web(client)

    cross_origin = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json=payload,
        headers={"Origin": "https://untrusted.example.com"},
    )

    assert cross_origin.status_code == 403
    assert client.get(BASE_URL).status_code == 200


def test_account_deletion_does_not_expose_sensitive_validation_input(
    account_client: tuple[TestClient, Engine],
) -> None:
    client, _ = account_client

    login_web(client)

    sensitive_value = "sensitive-password-" + "x" * 1024

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={
            "current_password": sensitive_value,
            "unexpected-sensitive-field": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 422
    assert response.headers["Cache-Control"] == "no-store"

    assert sensitive_value not in response.text
    assert TEST_PASSWORD not in response.text
    assert "unexpected-sensitive-field" not in response.text

    for error in response.json()["detail"]:
        assert set(error) == {"type", "loc", "msg"}

    assert client.get(BASE_URL).status_code == 200


def test_account_deletion_rolls_back_on_database_failure(
    populated_export_client: tuple[TestClient, Engine, dict[str, str]],
) -> None:
    client, engine, _ = populated_export_client

    with Session(engine) as session:
        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert other_user is not None

        other_user.is_admin = True

        session.execute(
            text(
                """
                CREATE TRIGGER prevent_test_account_deletion
                AFTER DELETE ON users
                BEGIN
                    SELECT RAISE(ABORT, 'Forced account deletion failure');
                END
                """
            )
        )

        session.commit()

    login_web(client)

    before_response = client.get(EXPORT_URL)
    assert before_response.status_code == 200

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={"current_password": TEST_PASSWORD},
        headers=ORIGIN,
    )

    assert response.status_code == 500
    assert response.json()["detail"] == ("Account deletion could not be completed.")

    assert "Forced account deletion failure" not in response.text
    assert client.get(BASE_URL).status_code == 200

    after_response = client.get(EXPORT_URL)
    assert after_response.status_code == 200

    before = before_response.json()
    after = after_response.json()

    assert after["data"] == before["data"]
    assert after["reference_data"] == before["reference_data"]


def test_account_deletion_rejects_cross_user_relationships(
    populated_export_client: tuple[TestClient, Engine, dict[str, str]],
) -> None:
    """Account deletion must not modify another user's personal records."""

    client, engine, ids = populated_export_client

    country_visit_id = UUID(ids["country_visit"])

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "goncalo"))
        other_user = session.scalar(select(User).where(User.username == "anotheruser"))

        assert user is not None
        assert other_user is not None

        user_id = user.id
        other_user_id = other_user.id

        # Ensure administrator protection does not mask the
        # ownership integrity check.
        other_user.is_admin = True

        country_visit = session.get(CountryVisit, country_visit_id)

        assert country_visit is not None
        assert country_visit.user_id == user_id

        other_city_visit = session.scalar(
            select(CityVisit).where(CityVisit.user_id == other_user_id).limit(1)
        )

        assert other_city_visit is not None

        other_city_visit_id = other_city_visit.id

        # Simulate an inconsistent relationship that bypassed
        # the application's ownership validation.
        other_city_visit.country_visit_id = country_visit_id

        session.commit()

    mobile_headers = login_mobile(client)
    login_web(client)

    response = client.request(
        "DELETE",
        DELETE_ACCOUNT_URL,
        json={"current_password": TEST_PASSWORD},
        headers=ORIGIN,
    )

    assert response.status_code == 500, response.text
    assert response.json() == {"detail": "Account deletion could not be completed."}
    assert response.headers["Cache-Control"] == "no-store"

    with Session(engine) as session:
        assert session.get(User, user_id) is not None
        assert session.get(User, other_user_id) is not None

        country_visit = session.get(
            CountryVisit,
            country_visit_id,
        )

        assert country_visit is not None
        assert country_visit.user_id == user_id

        other_city_visit = session.get(
            CityVisit,
            other_city_visit_id,
        )

        assert other_city_visit is not None
        assert other_city_visit.user_id == other_user_id

        # The failed deletion must not trigger ON DELETE SET NULL.
        assert other_city_visit.country_visit_id == country_visit_id

    # Both authentication methods must remain valid.
    assert WEB_SESSION_COOKIE in client.cookies
    assert client.get(BASE_URL).status_code == 200

    assert (
        client.get(
            BASE_URL,
            headers=mobile_headers,
        ).status_code
        == 200
    )
