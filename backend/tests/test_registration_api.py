"""Integration tests for the public registration API."""

from collections.abc import Generator
from pathlib import Path
from unittest.mock import patch
from uuid import UUID

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.security import verify_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.auth_session import AuthSession
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.services.registration import (
    RegistrationServiceUnavailableError,
)

REGISTRATION_ENDPOINT = "/api/v1/auth/register"

TEST_PASSWORD = "strong-test-password-123"

ADMIN_USERNAME = "administrator"
ADMIN_EMAIL = "administrator@example.com"


@pytest.fixture
def registration_client(
    tmp_path: Path,
) -> Generator[tuple[TestClient, Engine], None, None]:
    """Provide an isolated instance with public registration enabled."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'registration_api.db'}",
    )

    Base.metadata.create_all(engine)

    try:
        with Session(engine) as session:
            session.add_all(
                [
                    InstanceSettings(
                        id=1,
                        instance_name="BeenAround",
                        allow_public_registration=True,
                    ),
                    User(
                        username=ADMIN_USERNAME,
                        email=ADMIN_EMAIL,
                        display_name="Administrator",
                        password_hash="existing-administrator-hash",
                        is_active=True,
                        is_admin=True,
                    ),
                ],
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
            with Session(
                engine,
                autoflush=False,
                expire_on_commit=False,
            ) as session:
                yield session

        app.dependency_overrides[get_db] = override_get_db
        app.dependency_overrides[get_settings] = lambda: settings

        try:
            with TestClient(app) as client:
                yield client, engine

        finally:
            app.dependency_overrides.clear()

    finally:
        engine.dispose()


def registration_payload(**overrides) -> dict:
    """Build a valid public registration request."""

    return {
        "username": "traveluser",
        "email": "traveler@example.com",
        "display_name": "Travel User",
        "password": TEST_PASSWORD,
        **overrides,
    }


def set_registration_enabled(
    engine: Engine,
    *,
    enabled: bool,
) -> None:
    """Update the persisted registration policy."""

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.allow_public_registration = enabled

        session.commit()


def count_users(engine: Engine) -> int:
    """Return the number of persisted accounts."""

    with Session(engine) as session:
        return (
            session.scalar(
                select(func.count()).select_from(User),
            )
            or 0
        )


def count_auth_sessions(engine: Engine) -> int:
    """Return the number of persisted authentication sessions."""

    with Session(engine) as session:
        return (
            session.scalar(
                select(func.count()).select_from(AuthSession),
            )
            or 0
        )


def test_registration_creates_account(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 201

    body = response.json()

    assert set(body) == {
        "id",
        "username",
        "display_name",
    }

    assert body["username"] == "traveluser"
    assert body["display_name"] == "Travel User"

    user_id = UUID(body["id"])

    with Session(engine) as session:
        user = session.get(User, user_id)

        assert user is not None
        assert user.username == "traveluser"
        assert user.email == "traveler@example.com"
        assert user.display_name == "Travel User"
        assert user.is_active is True
        assert user.is_admin is False
        assert user.password_hash != TEST_PASSWORD

        assert verify_password(
            TEST_PASSWORD,
            user.password_hash,
        )

    assert count_users(engine) == 2


def test_registration_disables_response_caching(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, _ = registration_client

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert response.headers["cache-control"] == "no-store"


def test_registration_does_not_establish_authentication(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 201

    assert "set-cookie" not in response.headers
    assert "access_token" not in response.json()
    assert "refresh_token" not in response.json()

    assert count_auth_sessions(engine) == 0

    assert client.get("/api/v1/auth/me").status_code == 401

    assert client.get("/api/v1/auth/mobile/me").status_code == 401


def test_registration_accepts_minimal_request(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    response = client.post(
        REGISTRATION_ENDPOINT,
        json={
            "username": "minimaluser",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 201

    body = response.json()

    assert body["username"] == "minimaluser"
    assert body["display_name"] is None

    with Session(engine) as session:
        user = session.get(
            User,
            UUID(body["id"]),
        )

        assert user is not None
        assert user.email is None
        assert user.display_name is None
        assert user.is_active is True
        assert user.is_admin is False


def test_registration_normalizes_identity(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(
            username="  TravelUser  ",
            email="  TRAVELER@EXAMPLE.COM  ",
            display_name="  Travel User  ",
        ),
    )

    assert response.status_code == 201

    body = response.json()

    assert body["username"] == "traveluser"
    assert body["display_name"] == "Travel User"

    with Session(engine) as session:
        user = session.get(
            User,
            UUID(body["id"]),
        )

        assert user is not None
        assert user.email == "traveler@example.com"


def test_registration_rejects_disabled_policy(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    set_registration_enabled(
        engine,
        enabled=False,
    )

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 403

    assert response.json() == {
        "detail": "Public registration is not available.",
    }

    assert response.headers["cache-control"] == "no-store"
    assert "set-cookie" not in response.headers

    assert count_users(engine) == 1
    assert count_auth_sessions(engine) == 0


def test_registration_rejects_incomplete_initial_setup(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    with Session(engine) as session:
        administrator = session.scalar(
            select(User).where(
                User.username == ADMIN_USERNAME,
            ),
        )

        assert administrator is not None

        session.delete(administrator)
        session.commit()

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 403

    assert response.json() == {
        "detail": "Public registration is not available.",
    }

    assert response.headers["cache-control"] == "no-store"

    assert count_users(engine) == 0
    assert count_auth_sessions(engine) == 0


@pytest.mark.parametrize(
    "overrides",
    [
        {"username": ADMIN_USERNAME},
        {"email": ADMIN_EMAIL},
        {"username": "  ADMINISTRATOR  "},
        {"email": "  ADMINISTRATOR@EXAMPLE.COM  "},
        {
            "username": ADMIN_USERNAME,
            "email": ADMIN_EMAIL,
        },
    ],
    ids=[
        "duplicate-username",
        "duplicate-email",
        "normalized-username",
        "normalized-email",
        "duplicate-both",
    ],
)
def test_registration_rejects_existing_identity(
    registration_client: tuple[TestClient, Engine],
    overrides: dict,
) -> None:
    client, engine = registration_client

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(**overrides),
    )

    assert response.status_code == 409

    assert response.json() == {
        "detail": "Username or email already exists.",
    }

    assert response.headers["cache-control"] == "no-store"
    assert "set-cookie" not in response.headers

    assert count_users(engine) == 1
    assert count_auth_sessions(engine) == 0


def test_registration_rejects_missing_instance_settings(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        session.delete(settings)
        session.commit()

    response = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Public registration is temporarily unavailable.",
    }

    assert response.headers["cache-control"] == "no-store"
    assert "set-cookie" not in response.headers

    assert count_users(engine) == 1
    assert count_auth_sessions(engine) == 0


def test_registration_does_not_expose_internal_service_errors(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    internal_error = "Sensitive internal database information"

    with patch(
        "app.api.auth.register_user",
        side_effect=RegistrationServiceUnavailableError(
            internal_error,
        ),
    ):
        response = client.post(
            REGISTRATION_ENDPOINT,
            json=registration_payload(),
        )

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Public registration is temporarily unavailable.",
    }

    assert internal_error not in response.text

    assert response.headers["cache-control"] == "no-store"

    assert count_users(engine) == 1
    assert count_auth_sessions(engine) == 0


def test_registration_uses_current_persisted_policy(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, engine = registration_client

    public_info = client.get("/api/v1/instance")

    assert public_info.status_code == 200
    assert public_info.json()["registration_enabled"] is True

    set_registration_enabled(
        engine,
        enabled=False,
    )

    rejected = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert rejected.status_code == 403
    assert count_users(engine) == 1

    set_registration_enabled(
        engine,
        enabled=True,
    )

    accepted = client.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert accepted.status_code == 201
    assert count_users(engine) == 2
    assert count_auth_sessions(engine) == 0


def test_registration_openapi_contract(
    registration_client: tuple[TestClient, Engine],
) -> None:
    client, _ = registration_client

    response = client.get("/openapi.json")

    assert response.status_code == 200

    operation = response.json()["paths"][REGISTRATION_ENDPOINT]["post"]

    assert "security" not in operation

    assert operation["requestBody"]["required"] is True

    request_schema = operation["requestBody"]["content"]["application/json"]["schema"]

    assert request_schema["$ref"] == ("#/components/schemas/RegistrationRequest")

    responses = operation["responses"]

    assert set(responses) == {
        "201",
        "403",
        "409",
        "422",
        "503",
    }

    response_schema = responses["201"]["content"]["application/json"]["schema"]

    assert response_schema["$ref"] == ("#/components/schemas/RegistrationResponse")
