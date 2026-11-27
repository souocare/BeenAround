"""Integration tests for authenticated personal account endpoints."""

from collections.abc import Generator
from pathlib import Path
import json

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.security import hash_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.user import User
from app.models.user_preferences import UserPreferences
from app.models.country import Country
from app.models.user_continent_override import UserContinentOverride
from app.services.continent_assignment_policy import (
    CONTINENT_ASSIGNMENT_OPTIONS,
)

BASE_URL = "/api/v1/account/me"
TEST_PASSWORD = "correct-password-123"
PASSWORD_URL = "/api/v1/account/me/change-password"
NEW_PASSWORD = "updated-password-456"
PREFERENCES_URL = "/api/v1/account/preferences"

DEFAULT_PREFERENCES = {
    "appearance": "dark",
    "language": "en",
    "distance_unit": "km",
    "country_counting_system": "un195",
}
CONTINENT_ASSIGNMENTS_URL = "/api/v1/account/continent-assignments"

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
