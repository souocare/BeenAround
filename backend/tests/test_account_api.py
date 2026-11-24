"""Integration tests for authenticated personal account endpoints."""

from collections.abc import Generator
from pathlib import Path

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


BASE_URL = "/api/v1/account/me"
TEST_PASSWORD = "correct-password-123"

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
