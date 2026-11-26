"""Integration tests for administrator-only API endpoints."""

from collections.abc import Generator
from datetime import UTC, datetime
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.access_tokens import AccessTokenService
from app.core.config import Settings, get_settings
from app.core.security import hash_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository


ADMIN_OVERVIEW_URL = "/api/v1/admin/overview"

TEST_PASSWORD = "correct-password-123"

ORIGIN = {"Origin": "http://testserver"}

TEST_SECRET_KEY = "beenaround-test-secret-key-32-bytes-minimum"


@pytest.fixture
def admin_client(
    tmp_path: Path,
) -> Generator[tuple[TestClient, Engine, Settings], None, None]:
    """Create an isolated API environment with an admin and regular user."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'admin_api.db'}")

    Base.metadata.create_all(engine)

    with Session(engine) as session:
        session.add_all(
            [
                User(
                    username="admin",
                    email="admin@example.com",
                    display_name="Administrator",
                    password_hash=hash_password(TEST_PASSWORD),
                    is_admin=True,
                ),
                User(
                    username="regularuser",
                    email="regular@example.com",
                    display_name="Regular User",
                    password_hash=hash_password(TEST_PASSWORD),
                    is_admin=False,
                ),
            ]
        )

        session.commit()

    settings = Settings(
        _env_file=None,
        environment="development",
        csrf_allowed_origins=["http://testserver"],
        secret_key=TEST_SECRET_KEY,
    )

    app = create_app(settings=settings)

    def override_get_db() -> Generator[Session, None, None]:
        with Session(engine) as session:
            yield session

    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_settings] = lambda: settings

    with TestClient(app) as client:
        yield client, engine, settings

    app.dependency_overrides.clear()

    engine.dispose()


def login_web(
    client: TestClient,
    username: str,
) -> None:
    """Authenticate using a persistent Web session cookie."""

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
    username: str,
) -> dict[str, str]:
    """Authenticate using a Mobile Bearer access token."""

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


def set_user_admin(
    engine: Engine,
    *,
    username: str,
    is_admin: bool,
) -> None:
    """Change administrator privileges in the database."""

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == username))

        assert user is not None

        user.is_admin = is_admin

        session.commit()


def set_user_active(
    engine: Engine,
    *,
    username: str,
    is_active: bool,
) -> None:
    """Change account activation status in the database."""

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == username))

        assert user is not None

        user.is_active = is_active

        session.commit()


# ---------------------------------------------------------------------------
# Authentication
# ---------------------------------------------------------------------------


def test_admin_overview_requires_authentication(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """Unauthenticated requests must be rejected."""

    client, _, _ = admin_client

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 401


def test_admin_overview_rejects_invalid_web_cookie(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """An invalid Web session must not authorize access."""

    client, _, _ = admin_client

    client.cookies.set(
        "beenaround_session",
        "invalid-session",
        path="/api/v1",
    )

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 401


def test_admin_overview_rejects_invalid_bearer_token(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """An invalid Mobile token must not authorize access."""

    client, _, _ = admin_client

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers={
            "Authorization": "Bearer invalid-token",
        },
    )

    assert response.status_code == 401

    assert response.headers["www-authenticate"] == "Bearer"


def test_invalid_bearer_does_not_fall_back_to_admin_web_session(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """Invalid Bearer authentication must not fall back to a valid cookie."""

    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers={
            "Authorization": "Bearer invalid-token",
        },
    )

    assert response.status_code == 401


# ---------------------------------------------------------------------------
# Administrator access
# ---------------------------------------------------------------------------


def test_admin_overview_allows_web_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """A Web administrator can access the overview."""

    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200, response.text

    assert response.json() == {
        "users_count": 2,
    }


def test_admin_overview_allows_mobile_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """A Mobile administrator can access the overview."""

    client, _, _ = admin_client

    headers = login_mobile(client, "admin")

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert response.status_code == 200, response.text

    assert response.json() == {
        "users_count": 2,
    }


def test_admin_overview_rejects_regular_web_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """A regular Web user must receive HTTP 403."""

    client, _, _ = admin_client

    login_web(client, "regularuser")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 403

    assert response.json()["detail"] == ("Administrator access required.")


def test_admin_overview_rejects_regular_mobile_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """A regular Mobile user must receive HTTP 403."""

    client, _, _ = admin_client

    headers = login_mobile(client, "regularuser")

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert response.status_code == 403

    assert response.json()["detail"] == ("Administrator access required.")


def test_client_cannot_grant_itself_administrator_access(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """Client-supplied privilege information must be ignored."""

    client, _, _ = admin_client

    login_web(client, "regularuser")

    response = client.get(
        ADMIN_OVERVIEW_URL,
        params={
            "is_admin": "true",
        },
        headers={
            "X-Is-Admin": "true",
        },
    )

    assert response.status_code == 403


# ---------------------------------------------------------------------------
# Live authorization changes
# ---------------------------------------------------------------------------


def test_web_administrator_loses_access_after_demotion(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """Administrator privileges must be checked on every request."""

    client, engine, _ = admin_client

    login_web(client, "admin")

    initial = client.get(ADMIN_OVERVIEW_URL)

    assert initial.status_code == 200

    set_user_admin(
        engine,
        username="admin",
        is_admin=False,
    )

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 403


def test_mobile_administrator_loses_access_after_demotion(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """An existing Mobile token must not retain removed privileges."""

    client, engine, _ = admin_client

    headers = login_mobile(client, "admin")

    initial = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert initial.status_code == 200

    set_user_admin(
        engine,
        username="admin",
        is_admin=False,
    )

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert response.status_code == 403


def test_existing_web_session_recognizes_new_admin_privileges(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """A promoted user can use existing authentication."""

    client, engine, _ = admin_client

    login_web(client, "regularuser")

    initial = client.get(ADMIN_OVERVIEW_URL)

    assert initial.status_code == 403

    set_user_admin(
        engine,
        username="regularuser",
        is_admin=True,
    )

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200


def test_inactive_administrator_cannot_access_overview(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """Deactivated accounts must not access administrative endpoints."""

    client, engine, _ = admin_client

    login_web(client, "admin")

    set_user_active(
        engine,
        username="admin",
        is_active=False,
    )

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 401


# ---------------------------------------------------------------------------
# Mobile session revocation
# ---------------------------------------------------------------------------


def test_revoked_mobile_session_cannot_access_admin_overview(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """Revoking a Mobile session invalidates administrator access."""

    client, engine, settings = admin_client

    headers = login_mobile(client, "admin")

    initial = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert initial.status_code == 200

    token = headers["Authorization"].removeprefix("Bearer ")

    token_service = AccessTokenService(
        secret_key=settings.secret_key,
        expire_minutes=settings.access_token_expire_minutes,
    )

    claims = token_service.validate(token)

    with Session(engine) as session:
        auth_session = AuthSessionRepository(session).get_by_id(claims.session_id)

        assert auth_session is not None

        auth_session.revoked_at = datetime.now(UTC)

        session.commit()

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert response.status_code == 401


# ---------------------------------------------------------------------------
# Response contract
# ---------------------------------------------------------------------------


def test_admin_overview_exposes_only_aggregate_information(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """The overview must not expose individual account information."""

    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    body = response.json()

    assert set(body) == {"users_count"}

    assert body["users_count"] == 2

    assert "admin@example.com" not in response.text

    assert "regular@example.com" not in response.text


def test_admin_overview_counts_inactive_users(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    """The registered-user count includes inactive accounts."""

    client, engine, _ = admin_client

    set_user_active(
        engine,
        username="regularuser",
        is_active=False,
    )

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    assert response.json() == {
        "users_count": 2,
    }
