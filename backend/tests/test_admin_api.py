"""Integration tests for administrator-only API endpoints."""

from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from pathlib import Path
from threading import Barrier
from unittest.mock import patch
from uuid import UUID

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.engine import Engine
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.core.access_tokens import AccessTokenService
from app.core.auth_constants import WEB_SESSION_COOKIE
from app.core.config import Settings, get_settings
from app.core.security import hash_password, verify_password
from app.db.base import Base
from app.db.diagnostics import DatabaseDiagnostics, DatabaseHealth
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository
from app.schemas.admin import (
    AdminOverviewResponse,
    AdminUserCreateRequest,
    AdminUserPasswordResetRequest,
)
from app.services.auth_sessions import AuthSessionService
from app.services.admin_authorization import (
    InvalidActingAdministratorError,
    InvalidActingAdministratorSessionError,
)
from app.services.user_administration import (
    LastActiveAdministratorError,
    create_admin_user,
    reset_admin_user_password,
    revoke_admin_user_sessions,
    set_admin_user_active,
    set_admin_user_privileges,
)
from app.models.instance_settings import InstanceSettings
from app.schemas.instance_settings import InstanceSettingsResponse
from app.services.instance_settings import InstanceSettingsUnavailableError
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from app.services.user_administration import AdminUserAlreadyExistsError

ADMIN_OVERVIEW_URL = "/api/v1/admin/overview"
ADMIN_USERS_URL = "/api/v1/admin/users"
ADMIN_PASSWORD_RESET_PATH = "/password-reset"
ADMIN_SETTINGS_URL = "/api/v1/admin/settings"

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

@pytest.fixture
def admin_settings_client(
    admin_client: tuple[TestClient, Engine, Settings],
) -> tuple[TestClient, Engine, Settings]:
    """Provide an administrative API with persistent instance settings."""

    _, engine, _ = admin_client

    original_timestamp = datetime(
        2020,
        1,
        1,
        12,
        0,
        tzinfo=UTC,
    )

    with Session(engine) as session:
        session.add(
            InstanceSettings(
                id=1,
                instance_name="BeenAround",
                instance_description=None,
                allow_public_registration=False,
                created_at=original_timestamp,
                updated_at=original_timestamp,
            )
        )

        session.commit()

    return admin_client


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


def create_test_user(
    engine: Engine,
    *,
    username: str,
    email: str | None = None,
    is_active: bool = True,
    is_admin: bool = False,
) -> None:
    """Insert an additional user for administrative listing tests."""

    with Session(engine) as session:
        session.add(
            User(
                username=username,
                email=email,
                display_name=username.title(),
                password_hash=hash_password(TEST_PASSWORD),
                is_active=is_active,
                is_admin=is_admin,
            )
        )

        session.commit()


def get_test_user_id(engine: Engine, username: str) -> UUID:
    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == username))

        assert user is not None

        return user.id


def create_test_admin_session(
    engine: Engine,
    *,
    administrator_id: UUID,
) -> UUID:
    """Create a real authenticated Web session for service-level tests."""

    with Session(engine) as session:
        service = AuthSessionService(
            session=session,
            repository=AuthSessionRepository(session),
            idle_expire_days=30,
        )

        created = service.create(
            user_id=administrator_id,
            session_type=AuthSessionType.WEB,
        )

        return created.session.id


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

    assert response.headers["cache-control"] == "no-store"

    overview = AdminOverviewResponse.model_validate(
        response.json()
    )

    assert overview.users is not None
    assert overview.users.registered_count == 2
    assert overview.users.active_count == 2
    assert overview.users.admin_count == 1

    assert overview.sessions is not None
    assert overview.sessions.active_count == 1

    assert overview.health.api == "operational"
    assert overview.health.database == DatabaseHealth.OPERATIONAL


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

    assert response.headers["cache-control"] == "no-store"

    overview = AdminOverviewResponse.model_validate(
        response.json()
    )

    assert overview.users is not None
    assert overview.users.registered_count == 2
    assert overview.users.active_count == 2
    assert overview.users.admin_count == 1

    assert overview.sessions is not None
    assert overview.sessions.active_count == 1

    assert overview.health.api == "operational"
    assert overview.health.database == DatabaseHealth.OPERATIONAL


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

    client, engine, settings = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"

    body = response.json()

    assert set(body) == {
        "generated_at",
        "application",
        "health",
        "database",
        "users",
        "sessions",
        "travel_records",
    }

    assert set(body["application"]) == {
        "name",
        "version",
        "environment",
        "started_at",
        "uptime_seconds",
    }

    assert set(body["health"]) == {
        "api",
        "database",
    }

    assert set(body["database"]) == {
        "engine",
        "size_bytes",
        "migrations",
    }

    assert set(body["database"]["migrations"]) == {
        "status",
        "current_revisions",
        "expected_revisions",
    }

    assert set(body["users"]) == {
        "registered_count",
        "active_count",
        "inactive_count",
        "admin_count",
        "active_admin_count",
    }

    assert set(body["sessions"]) == {
        "active_count",
    }

    assert set(body["travel_records"]) == {
        "country_visits_count",
        "city_visits_count",
        "flights_count",
        "trips_count",
    }

    assert body["users"]["registered_count"] == 2

    assert "admin@example.com" not in response.text
    assert "regular@example.com" not in response.text
    assert "regularuser" not in response.text
    assert "Regular User" not in response.text
    assert TEST_PASSWORD not in response.text
    assert TEST_SECRET_KEY not in response.text
    assert settings.database_url not in response.text

    assert engine.url.database is not None
    assert engine.url.database not in response.text

    with Session(engine) as session:
        users = session.scalars(select(User)).all()

        for user in users:
            assert str(user.id) not in response.text
            assert user.id.hex not in response.text
            assert user.password_hash not in response.text

        auth_sessions = session.scalars(
            select(AuthSession)
        ).all()

        for auth_session in auth_sessions:
            assert str(auth_session.id) not in response.text
            assert auth_session.id.hex not in response.text
            assert auth_session.credential_hash not in response.text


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

    assert response.json()["users"] == {
        "registered_count": 2,
        "active_count": 1,
        "inactive_count": 1,
        "admin_count": 1,
        "active_admin_count": 1,
    }

def test_admin_overview_reports_application_metadata(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, settings = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    application = response.json()["application"]

    assert application["name"] == settings.app_name
    assert application["environment"] == settings.environment
    assert application["version"] == client.app.version
    assert application["started_at"] is not None
    assert application["uptime_seconds"] >= 0


def test_admin_overview_reports_actual_database_size(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    database = response.json()["database"]

    assert database["engine"] == "sqlite"
    assert engine.url.database is not None

    assert database["size_bytes"] == Path(
        engine.url.database
    ).stat().st_size


def test_admin_overview_reports_unversioned_database(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    migrations = response.json()["database"]["migrations"]

    assert migrations["status"] == "unversioned"
    assert migrations["current_revisions"] == []
    assert migrations["expected_revisions"]


def test_admin_overview_reports_empty_travel_records(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    assert response.json()["travel_records"] == {
        "country_visits_count": 0,
        "city_visits_count": 0,
        "flights_count": 0,
        "trips_count": 0,
    }


def test_admin_overview_counts_web_and_mobile_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")
    login_mobile(client, "admin")
    login_mobile(client, "regularuser")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200

    assert response.json()["sessions"] == {
        "active_count": 3,
    }


def test_admin_overview_returns_partial_database_diagnostics(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    with patch(
        "app.services.admin_overview.get_database_diagnostics",
        return_value=DatabaseDiagnostics(
            engine="sqlite",
            health=DatabaseHealth.UNAVAILABLE,
            size_bytes=None,
        ),
    ):
        response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"

    body = response.json()

    assert body["health"] == {
        "api": "operational",
        "database": "unavailable",
    }

    assert body["database"] == {
        "engine": "sqlite",
        "size_bytes": None,
        "migrations": {
            "status": "unknown",
            "current_revisions": None,
            "expected_revisions": None,
        },
    }

    assert body["users"] is None
    assert body["sessions"] is None
    assert body["travel_records"] is None


def test_admin_overview_returns_safe_database_failure(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    with patch(
        "app.services.admin_overview.get_user_aggregates",
        side_effect=OperationalError(
            "SELECT sensitive_database_information",
            {},
            RuntimeError("Internal database connection details"),
        ),
    ):
        response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 503
    assert response.headers["cache-control"] == "no-store"

    assert response.json() == {
        "detail": "Administrative metrics are temporarily unavailable.",
    }

    assert "sensitive_database_information" not in response.text
    assert "Internal database connection details" not in response.text


def test_admin_overview_does_not_collect_metrics_for_regular_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "regularuser")

    with patch(
        "app.api.admin.collect_admin_overview"
    ) as collect_overview:
        response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 403

    collect_overview.assert_not_called()


def test_admin_overview_does_not_collect_metrics_without_authentication(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    with patch(
        "app.api.admin.collect_admin_overview"
    ) as collect_overview:
        response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 401

    collect_overview.assert_not_called()

# ---------------------------------------------------------------------------
# Administrative user listing
# ---------------------------------------------------------------------------


def test_admin_users_requires_authentication(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    response = client.get(ADMIN_USERS_URL)

    assert response.status_code == 401


def test_admin_users_rejects_regular_web_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "regularuser")

    response = client.get(ADMIN_USERS_URL)

    assert response.status_code == 403


def test_admin_users_rejects_regular_mobile_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    headers = login_mobile(client, "regularuser")

    response = client.get(
        ADMIN_USERS_URL,
        headers=headers,
    )

    assert response.status_code == 403


def test_admin_users_allows_web_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_USERS_URL)

    assert response.status_code == 200, response.text

    body = response.json()

    assert body["total"] == 2

    assert body["limit"] == 25

    assert body["offset"] == 0

    assert len(body["items"]) == 2


def test_admin_users_allows_mobile_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    headers = login_mobile(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        headers=headers,
    )

    assert response.status_code == 200, response.text

    assert response.json()["total"] == 2


def test_admin_users_searches_username_case_insensitively(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"search": "REGULAR"},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1

    assert body["items"][0]["username"] == "regularuser"


def test_admin_users_searches_email_case_insensitively(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"search": "ADMIN@EXAMPLE.COM"},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1

    assert body["items"][0]["username"] == "admin"


def test_admin_users_ignores_surrounding_search_whitespace(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"search": "  REGULAR  "},
    )

    assert response.status_code == 200

    assert response.json()["total"] == 1


def test_admin_users_treats_search_wildcards_literally(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"search": "%"},
    )

    assert response.status_code == 200

    assert response.json()["total"] == 0

    response = client.get(
        ADMIN_USERS_URL,
        params={"search": "_"},
    )

    assert response.status_code == 200

    assert response.json()["total"] == 0


def test_admin_users_filters_active_accounts(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="inactiveuser",
        is_active=False,
    )

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"is_active": "false"},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1

    assert body["items"][0]["username"] == "inactiveuser"

    assert body["items"][0]["is_active"] is False


def test_admin_users_filters_administrators(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"is_admin": "true"},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1

    assert body["items"][0]["username"] == "admin"

    assert body["items"][0]["is_admin"] is True


def test_admin_users_combines_filters(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="inactiveadmin",
        is_active=False,
        is_admin=True,
    )

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={
            "is_active": "false",
            "is_admin": "true",
        },
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1

    assert body["items"][0]["username"] == "inactiveadmin"


def test_admin_users_supports_stable_pagination(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    for username in ("alice", "bob", "charlie"):
        create_test_user(
            engine,
            username=username,
        )

    login_web(client, "admin")

    first_page = client.get(
        ADMIN_USERS_URL,
        params={
            "limit": 2,
            "offset": 0,
        },
    )

    second_page = client.get(
        ADMIN_USERS_URL,
        params={
            "limit": 2,
            "offset": 2,
        },
    )

    assert first_page.status_code == 200
    assert second_page.status_code == 200

    first = first_page.json()
    second = second_page.json()

    assert first["total"] == 5
    assert second["total"] == 5

    assert [item["username"] for item in first["items"]] == [
        "admin",
        "alice",
    ]

    assert [item["username"] for item in second["items"]] == [
        "bob",
        "charlie",
    ]


def test_admin_users_returns_empty_page_beyond_total(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"offset": 100},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["items"] == []
    assert body["total"] == 2
    assert body["offset"] == 100


@pytest.mark.parametrize(
    "params",
    [
        {"limit": 0},
        {"limit": 101},
        {"offset": -1},
        {"limit": "invalid"},
        {"is_admin": "invalid"},
        {"is_active": "invalid"},
        {"search": "a" * 201},
    ],
)
def test_admin_users_rejects_invalid_parameters(
    admin_client: tuple[TestClient, Engine, Settings],
    params: dict[str, object],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params=params,
    )

    assert response.status_code == 422


def test_admin_users_response_contains_only_allowed_fields(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_USERS_URL)

    assert response.status_code == 200

    body = response.json()

    assert set(body) == {
        "items",
        "total",
        "limit",
        "offset",
    }

    assert len(body["items"]) == 2

    expected_fields = {
        "id",
        "username",
        "email",
        "display_name",
        "is_active",
        "is_admin",
        "created_at",
    }

    for user in body["items"]:
        assert set(user) == expected_fields

        assert user["id"]
        assert user["created_at"]

    assert TEST_PASSWORD not in response.text

    assert "password_hash" not in response.text

    assert "credential_hash" not in response.text

    assert "access_token" not in response.text

    assert "refresh_token" not in response.text


def test_admin_users_response_disables_caching(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_USERS_URL)

    assert response.status_code == 200

    assert response.headers["cache-control"] == "no-store"


def test_admin_users_supports_null_email(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="noemail",
        email=None,
    )

    login_web(client, "admin")

    response = client.get(
        ADMIN_USERS_URL,
        params={"search": "noemail"},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["total"] == 1
    assert body["items"][0]["email"] is None


def test_demoted_administrator_cannot_list_users(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    login_web(client, "admin")

    initial = client.get(ADMIN_USERS_URL)

    assert initial.status_code == 200

    set_user_admin(
        engine,
        username="admin",
        is_admin=False,
    )

    response = client.get(ADMIN_USERS_URL)

    assert response.status_code == 403


def test_admin_can_create_user_with_web_session(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        headers=ORIGIN,
        json={
            "username": "NewUser",
            "email": "NEW@example.com",
            "display_name": "New User",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 201, response.text

    body = response.json()

    assert body["username"] == "newuser"
    assert body["email"] == "new@example.com"
    assert body["display_name"] == "New User"
    assert body["is_admin"] is False
    assert body["is_active"] is True

    assert set(body) == {
        "id",
        "username",
        "email",
        "display_name",
        "is_active",
        "is_admin",
        "created_at",
    }

    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "newuser"))

        assert user is not None

        assert user.password_hash != TEST_PASSWORD

        assert user.password_hash.startswith("$argon2")


def test_admin_can_create_user_with_mobile_token(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    headers = login_mobile(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        headers=headers,
        json={
            "username": "mobileuser",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 201, response.text

    body = response.json()

    assert body["username"] == "mobileuser"
    assert body["email"] is None
    assert body["display_name"] is None
    assert body["is_admin"] is False
    assert body["is_active"] is True


def test_regular_user_cannot_create_accounts(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    login_web(client, "regularuser")

    response = client.post(
        ADMIN_USERS_URL,
        headers=ORIGIN,
        json={
            "username": "forbiddenuser",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 403

    with Session(engine) as session:
        assert session.scalar(select(User).where(User.username == "forbiddenuser")) is None


def test_admin_creation_rejects_duplicate_username(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        headers=ORIGIN,
        json={
            "username": "REGULARUSER",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 409


def test_admin_creation_rejects_duplicate_email(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        headers=ORIGIN,
        json={
            "username": "differentuser",
            "email": "REGULAR@example.com",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 409


@pytest.mark.parametrize(
    "payload",
    [
        {
            "username": "ab",
            "password": TEST_PASSWORD,
        },
        {
            "username": "invalid username",
            "password": TEST_PASSWORD,
        },
        {
            "username": "validuser",
            "password": "short",
        },
        {
            "username": "validuser",
            "email": "invalid-email",
            "password": TEST_PASSWORD,
        },
        {
            "username": "validuser",
            "password": TEST_PASSWORD,
            "is_admin": "invalid",
        },
        {
            "username": "validuser",
            "password": TEST_PASSWORD,
            "password_hash": "injected",
        },
        {
            "username": "validuser",
            "password": TEST_PASSWORD,
            "id": "550e8400-e29b-41d4-a716-446655440000",
        },
    ],
)
def test_admin_creation_rejects_invalid_payloads(
    admin_client: tuple[TestClient, Engine, Settings],
    payload: dict[str, object],
) -> None:
    client, _engine, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        headers=ORIGIN,
        json=payload,
    )

    assert response.status_code == 422


def test_admin_can_create_another_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        headers=ORIGIN,
        json={
            "username": "secondadmin",
            "password": TEST_PASSWORD,
            "is_admin": True,
        },
    )

    assert response.status_code == 201, response.text

    body = response.json()

    assert body["is_admin"] is True

    with Session(engine) as session:
        user = session.scalar(select(User).where(User.username == "secondadmin"))

        assert user is not None
        assert user.is_admin is True


def test_admin_can_deactivate_regular_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/status",
        headers=ORIGIN,
        json={"is_active": False},
    )

    assert response.status_code == 200, response.text
    assert response.json()["is_active"] is False
    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        user = session.get(User, target_id)

        assert user is not None
        assert user.is_active is False


def test_admin_can_reactivate_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    set_user_active(
        engine,
        username="regularuser",
        is_active=False,
    )

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/status",
        headers=ORIGIN,
        json={"is_active": True},
    )

    assert response.status_code == 200
    assert response.json()["is_active"] is True


def test_admin_cannot_deactivate_self(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{admin_id}/status",
        headers=ORIGIN,
        json={"is_active": False},
    )

    assert response.status_code == 409

    with Session(engine) as session:
        admin = session.get(User, admin_id)

        assert admin is not None
        assert admin.is_active is True


def test_deactivation_revokes_all_target_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    # Create an authenticated Mobile session for the target.
    mobile_headers = login_mobile(client, "regularuser")

    # Create a Web session for the same target.
    login_web(client, "regularuser")

    # Restore the acting administrator's Web session.
    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/status",
        headers=ORIGIN,
        json={"is_active": False},
    )

    assert response.status_code == 200

    with Session(engine) as session:
        sessions = list(
            session.scalars(select(AuthSession).where(AuthSession.user_id == target_id))
        )

        assert len(sessions) >= 2
        assert all(auth_session.revoked_at is not None for auth_session in sessions)

    # Previously issued credentials must no longer authenticate.
    rejected = client.get(
        ADMIN_USERS_URL,
        headers=mobile_headers,
    )

    assert rejected.status_code == 401


def test_concurrent_admin_deactivations_preserve_active_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_a_id = get_test_user_id(engine, "admin")

    create_test_user(
        engine,
        username="secondadmin",
        is_admin=True,
    )

    admin_b_id = get_test_user_id(engine, "secondadmin")

    admin_a_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_a_id,
    )

    admin_b_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_b_id,
    )

    barrier = Barrier(2)

    def deactivate_other(
        acting_id: UUID,
        auth_session_id: UUID,
        target_id: UUID,
    ) -> str:
        with Session(engine) as session:
            barrier.wait(timeout=10)

            try:
                set_admin_user_active(
                    session=session,
                    administrator_id=acting_id,
                    auth_session_id=auth_session_id,
                    target_user_id=target_id,
                    is_active=False,
                )
                return "success"

            except (
                LastActiveAdministratorError,
                InvalidActingAdministratorError,
                InvalidActingAdministratorSessionError,
            ):
                return "rejected"

    with ThreadPoolExecutor(max_workers=2) as executor:
        future_a = executor.submit(
            deactivate_other,
            admin_a_id,
            admin_a_session_id,
            admin_b_id,
        )

        future_b = executor.submit(
            deactivate_other,
            admin_b_id,
            admin_b_session_id,
            admin_a_id,
        )

        results = [
            future_a.result(),
            future_b.result(),
        ]

    assert sorted(results) == [
        "rejected",
        "success",
    ]

    with Session(engine) as session:
        active_admins = session.scalar(
            select(func.count(User.id)).where(
                User.is_active.is_(True),
                User.is_admin.is_(True),
            )
        )

    assert active_admins == 1


def test_deactivation_rolls_back_if_session_revocation_fails(
    admin_client: tuple[TestClient, Engine, Settings],
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")
    target_id = get_test_user_id(engine, "regularuser")
    auth_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_id,
    )

    def fail_revocation(
        self: AuthSessionRepository,
        *,
        user_id: UUID,
        now: datetime,
    ) -> int:
        raise RuntimeError("Simulated session revocation failure")

    monkeypatch.setattr(
        AuthSessionRepository,
        "revoke_all_sessions",
        fail_revocation,
    )

    with (
        Session(engine) as session,
        pytest.raises(
            RuntimeError,
            match="Simulated session revocation failure",
        ),
    ):
        set_admin_user_active(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            target_user_id=target_id,
            is_active=False,
        )

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.is_active is True


def test_admin_can_promote_regular_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/admin-status",
        headers=ORIGIN,
        json={"is_admin": True},
    )

    assert response.status_code == 200, response.text
    assert response.json()["is_admin"] is True
    assert response.json()["is_active"] is True
    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.is_admin is True


def test_admin_can_demote_another_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="secondadmin",
        is_admin=True,
    )

    target_id = get_test_user_id(engine, "secondadmin")

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/admin-status",
        headers=ORIGIN,
        json={"is_admin": False},
    )

    assert response.status_code == 200, response.text
    assert response.json()["is_admin"] is False

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.is_admin is False
        assert target.is_active is True


def test_administrator_cannot_demote_self(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{admin_id}/admin-status",
        headers=ORIGIN,
        json={"is_admin": False},
    )

    assert response.status_code == 409

    with Session(engine) as session:
        admin = session.get(User, admin_id)

        assert admin is not None
        assert admin.is_admin is True


def test_admin_can_promote_inactive_account_without_activating_it(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="inactiveuser",
        is_active=False,
    )

    target_id = get_test_user_id(engine, "inactiveuser")

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/admin-status",
        headers=ORIGIN,
        json={"is_admin": True},
    )

    assert response.status_code == 200

    body = response.json()

    assert body["is_admin"] is True
    assert body["is_active"] is False


@pytest.mark.parametrize(
    ("username", "requested_admin_status"),
    [
        ("admin", True),
        ("regularuser", False),
    ],
)
def test_admin_privilege_update_is_idempotent(
    admin_client: tuple[TestClient, Engine, Settings],
    username: str,
    requested_admin_status: bool,
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, username)

    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/admin-status",
        headers=ORIGIN,
        json={"is_admin": requested_admin_status},
    )

    assert response.status_code == 200, response.text

    assert response.json()["is_admin"] is requested_admin_status


def test_demoted_administrator_loses_api_access_without_session_revocation(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="secondadmin",
        is_admin=True,
    )

    target_id = get_test_user_id(engine, "secondadmin")

    second_admin_headers = login_mobile(
        client,
        "secondadmin",
    )

    # Confirm that the second administrator initially has access.
    initial_response = client.get(
        ADMIN_USERS_URL,
        headers=second_admin_headers,
    )

    assert initial_response.status_code == 200

    # Authenticate as the original administrator.
    login_web(client, "admin")

    response = client.patch(
        f"{ADMIN_USERS_URL}/{target_id}/admin-status",
        headers=ORIGIN,
        json={"is_admin": False},
    )

    assert response.status_code == 200

    # The previously valid Mobile session no longer provides
    # administrative authorization.
    denied_response = client.get(
        ADMIN_USERS_URL,
        headers=second_admin_headers,
    )

    assert denied_response.status_code == 403

    # Verify that the underlying authentication session remains
    # present and has not been revoked.
    with Session(engine) as session:
        auth_sessions = AuthSessionRepository(session).list_by_user(target_id)

        assert auth_sessions
        assert all(auth_session.revoked_at is None for auth_session in auth_sessions)


def test_concurrent_admin_demotions_preserve_active_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_a_id = get_test_user_id(engine, "admin")

    create_test_user(
        engine,
        username="secondadmin",
        is_admin=True,
    )

    admin_b_id = get_test_user_id(engine, "secondadmin")

    admin_a_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_a_id,
    )

    admin_b_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_b_id,
    )

    barrier = Barrier(2)

    def demote_other(
        acting_id: UUID,
        auth_session_id: UUID,
        target_id: UUID,
    ) -> str:
        with Session(engine) as session:
            barrier.wait(timeout=10)

            try:
                set_admin_user_privileges(
                    session=session,
                    administrator_id=acting_id,
                    auth_session_id=auth_session_id,
                    target_user_id=target_id,
                    is_admin=False,
                )
                return "success"

            except (
                LastActiveAdministratorError,
                InvalidActingAdministratorError,
            ):
                return "rejected"

    with ThreadPoolExecutor(max_workers=2) as executor:
        future_a = executor.submit(
            demote_other,
            admin_a_id,
            admin_a_session_id,
            admin_b_id,
        )

        future_b = executor.submit(
            demote_other,
            admin_b_id,
            admin_b_session_id,
            admin_a_id,
        )

        results = [
            future_a.result(),
            future_b.result(),
        ]

    assert sorted(results) == [
        "rejected",
        "success",
    ]

    with Session(engine) as session:
        active_admins = session.scalar(
            select(func.count(User.id)).where(
                User.is_active.is_(True),
                User.is_admin.is_(True),
            )
        )

    assert active_admins == 1


def test_concurrent_deactivation_and_demotion_preserve_administrator(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_a_id = get_test_user_id(engine, "admin")

    create_test_user(
        engine,
        username="secondadmin",
        is_admin=True,
    )

    admin_b_id = get_test_user_id(engine, "secondadmin")

    admin_a_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_a_id,
    )

    admin_b_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_b_id,
    )

    barrier = Barrier(2)

    def deactivate_b() -> str:
        with Session(engine) as session:
            barrier.wait(timeout=10)

            try:
                set_admin_user_active(
                    session=session,
                    administrator_id=admin_a_id,
                    auth_session_id=admin_a_session_id,
                    target_user_id=admin_b_id,
                    is_active=False,
                )
                return "success"

            except (
                LastActiveAdministratorError,
                InvalidActingAdministratorError,
            ):
                return "rejected"

    def demote_a() -> str:
        with Session(engine) as session:
            barrier.wait(timeout=10)

            try:
                set_admin_user_privileges(
                    session=session,
                    administrator_id=admin_b_id,
                    auth_session_id=admin_b_session_id,
                    target_user_id=admin_a_id,
                    is_admin=False,
                )
                return "success"

            except (
                LastActiveAdministratorError,
                InvalidActingAdministratorError,
            ):
                return "rejected"

    with ThreadPoolExecutor(max_workers=2) as executor:
        future_a = executor.submit(deactivate_b)
        future_b = executor.submit(demote_a)

        results = [
            future_a.result(),
            future_b.result(),
        ]

    assert sorted(results) == [
        "rejected",
        "success",
    ]

    with Session(engine) as session:
        active_admins = session.scalar(
            select(func.count(User.id)).where(
                User.is_active.is_(True),
                User.is_admin.is_(True),
            )
        )

    assert active_admins == 1


def test_admin_can_reset_user_password_with_web_session(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    login_web(client, "admin")

    new_password = "new-secure-password-456"

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/password-reset",
        headers=ORIGIN,
        json={"new_password": new_password},
    )

    assert response.status_code == 204, response.text
    assert response.content == b""
    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.password_hash != new_password
        assert verify_password(
            new_password,
            target.password_hash,
        )

        assert target.is_active is True
        assert target.is_admin is False


def test_admin_can_reset_password_with_mobile_token(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    headers = login_mobile(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/password-reset",
        headers=headers,
        json={
            "new_password": "mobile-reset-password-456",
        },
    )

    assert response.status_code == 204, response.text

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert verify_password(
            "mobile-reset-password-456",
            target.password_hash,
        )


def test_admin_cannot_reset_own_password(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")

    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{admin_id}/password-reset",
        headers=ORIGIN,
        json={
            "new_password": "different-password-456",
        },
    )

    assert response.status_code == 409

    with Session(engine) as session:
        admin = session.get(User, admin_id)

        assert admin is not None
        assert verify_password(
            TEST_PASSWORD,
            admin.password_hash,
        )


def test_admin_password_reset_rejects_password_reuse(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/password-reset",
        headers=ORIGIN,
        json={
            "new_password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 422

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert verify_password(
            TEST_PASSWORD,
            target.password_hash,
        )


def test_admin_password_reset_revokes_all_target_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    # Create an authenticated Mobile session for the target.
    old_mobile_headers = login_mobile(client, "regularuser")

    # Create a Web session for the target.
    login_web(client, "regularuser")

    # Authenticate as the acting administrator.
    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/password-reset",
        headers=ORIGIN,
        json={
            "new_password": "new-password-after-reset-456",
        },
    )

    assert response.status_code == 204

    with Session(engine) as session:
        sessions = AuthSessionRepository(session).list_by_user(target_id)

        assert len(sessions) >= 2
        assert all(auth_session.revoked_at is not None for auth_session in sessions)

    # An existing Mobile access token must no longer authenticate.
    rejected = client.get(
        "/api/v1/account/me",
        headers=old_mobile_headers,
    )

    assert rejected.status_code == 401


def test_admin_password_reset_replaces_login_credentials(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    login_web(client, "admin")

    new_password = "replacement-password-456"

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/password-reset",
        headers=ORIGIN,
        json={
            "new_password": new_password,
        },
    )

    assert response.status_code == 204

    old_login = client.post(
        "/api/v1/auth/login",
        headers=ORIGIN,
        json={
            "login": "regularuser",
            "password": TEST_PASSWORD,
        },
    )

    assert old_login.status_code == 401

    new_login = client.post(
        "/api/v1/auth/login",
        headers=ORIGIN,
        json={
            "login": "regularuser",
            "password": new_password,
        },
    )

    assert new_login.status_code == 200


def test_admin_password_reset_rolls_back_if_revocation_fails(
    admin_client: tuple[TestClient, Engine, Settings],
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")
    target_id = get_test_user_id(engine, "regularuser")

    # Establish a real acting authentication session.
    with Session(engine) as session:
        from app.models.auth_session import AuthSessionType
        from app.services.auth_sessions import AuthSessionService

        repository = AuthSessionRepository(session)

        created = AuthSessionService(
            session=session,
            repository=repository,
            idle_expire_days=30,
        ).create(
            user_id=admin_id,
            session_type=AuthSessionType.WEB,
        )

        auth_session_id = created.session.id

    def fail_revocation(
        self: AuthSessionRepository,
        *,
        user_id: UUID,
        now: datetime,
    ) -> int:
        raise RuntimeError("Simulated session revocation failure")

    monkeypatch.setattr(
        AuthSessionRepository,
        "revoke_all_sessions",
        fail_revocation,
    )

    data = AdminUserPasswordResetRequest(
        new_password="new-password-that-must-rollback",
    )

    with (
        Session(engine) as session,
        pytest.raises(
            RuntimeError,
            match="Simulated session revocation failure",
        ),
    ):
        reset_admin_user_password(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            target_user_id=target_id,
            data=data,
        )

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert verify_password(
            TEST_PASSWORD,
            target.password_hash,
        )


def test_admin_password_reset_rejects_revoked_acting_session(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")
    target_id = get_test_user_id(engine, "regularuser")

    with Session(engine) as session:
        from app.models.auth_session import AuthSessionType
        from app.services.auth_sessions import AuthSessionService

        repository = AuthSessionRepository(session)

        service = AuthSessionService(
            session=session,
            repository=repository,
            idle_expire_days=30,
        )

        created = service.create(
            user_id=admin_id,
            session_type=AuthSessionType.WEB,
        )

        auth_session_id = created.session.id

        service.revoke(
            session_id=auth_session_id,
        )

    with (
        Session(engine) as session,
        pytest.raises(
            InvalidActingAdministratorSessionError,
        ),
    ):
        reset_admin_user_password(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            target_user_id=target_id,
            data=AdminUserPasswordResetRequest(
                new_password="another-secure-password-456",
            ),
        )

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert verify_password(
            TEST_PASSWORD,
            target.password_hash,
        )


def test_admin_can_revoke_all_target_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    # Create a Mobile session for the target.
    mobile_headers = login_mobile(
        client,
        "regularuser",
    )

    # Create a Web session for the target.
    login_web(client, "regularuser")

    # Authenticate as the administrator.
    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke",
        headers=ORIGIN,
    )

    assert response.status_code == 200, response.text

    body = response.json()

    assert body == {
        "revoked_count": 2,
    }

    assert response.headers["cache-control"] == "no-store"

    with Session(engine) as session:
        sessions = AuthSessionRepository(session).list_by_user(target_id)

        assert len(sessions) == 2

        assert all(auth_session.revoked_at is not None for auth_session in sessions)

    # Previously issued credentials must no longer authenticate.
    rejected = client.get(
        "/api/v1/account/me",
        headers=mobile_headers,
    )

    assert rejected.status_code == 401


def test_admin_session_revocation_is_idempotent(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    login_mobile(client, "regularuser")

    login_web(client, "admin")

    url = f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke"

    first_response = client.post(
        url,
        headers=ORIGIN,
    )

    second_response = client.post(
        url,
        headers=ORIGIN,
    )

    assert first_response.status_code == 200
    assert second_response.status_code == 200

    assert first_response.json() == {
        "revoked_count": 1,
    }

    assert second_response.json() == {
        "revoked_count": 0,
    }


def test_admin_cannot_revoke_own_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")

    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{admin_id}/sessions/revoke",
        headers=ORIGIN,
    )

    assert response.status_code == 409

    # The administrative session must remain valid.
    follow_up = client.get(
        ADMIN_USERS_URL,
    )

    assert follow_up.status_code == 200


def test_mobile_admin_can_revoke_target_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    # Create a Web session for the target user.
    login_web(client, "regularuser")

    # Authenticate the acting administrator through Mobile.
    admin_headers = login_mobile(
        client,
        "admin",
    )

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke",
        headers={
            **admin_headers,
            **ORIGIN,
        },
    )

    assert response.status_code == 200, response.text

    assert response.json() == {
        "revoked_count": 1,
    }

    assert response.headers["cache-control"] == "no-store"

    # The administrator's Mobile session must remain valid.
    follow_up = client.get(
        ADMIN_USERS_URL,
        headers=admin_headers,
    )

    assert follow_up.status_code == 200


@pytest.mark.parametrize(
    "authentication_type",
    [
        "web",
        "mobile",
    ],
)
def test_regular_user_cannot_revoke_other_user_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
    authentication_type: str,
) -> None:
    client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")

    if authentication_type == "web":
        login_web(client, "regularuser")
        headers = ORIGIN
    else:
        headers = login_mobile(
            client,
            "regularuser",
        )

    response = client.post(
        f"{ADMIN_USERS_URL}/{admin_id}/sessions/revoke",
        headers=headers,
    )

    assert response.status_code == 403


def test_admin_session_revocation_requires_authentication(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke",
        headers=ORIGIN,
    )

    assert response.status_code == 401


def test_admin_session_revocation_rejects_unknown_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    from uuid import uuid4

    client, _, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{uuid4()}/sessions/revoke",
        headers=ORIGIN,
    )

    assert response.status_code == 404


def test_admin_session_revocation_preserves_account(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None

        original_password_hash = target.password_hash
        original_username = target.username
        original_email = target.email
        original_admin_status = target.is_admin
        original_active_status = target.is_active

    login_mobile(client, "regularuser")
    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke",
        headers=ORIGIN,
    )

    assert response.status_code == 200

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None

        assert target.password_hash == original_password_hash
        assert target.username == original_username
        assert target.email == original_email
        assert target.is_admin == original_admin_status
        assert target.is_active == original_active_status


def test_admin_can_revoke_another_admin_sessions(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    create_test_user(
        engine,
        username="secondadmin",
        is_admin=True,
    )

    target_id = get_test_user_id(
        engine,
        "secondadmin",
    )

    target_headers = login_mobile(
        client,
        "secondadmin",
    )

    login_web(client, "admin")

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke",
        headers=ORIGIN,
    )

    assert response.status_code == 200
    assert response.json()["revoked_count"] == 1

    # The target administrator loses authentication, not their role.
    rejected = client.get(
        ADMIN_USERS_URL,
        headers=target_headers,
    )

    assert rejected.status_code == 401

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.is_admin is True
        assert target.is_active is True


def test_admin_session_revocation_rejects_revoked_acting_session(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")
    target_id = get_test_user_id(engine, "regularuser")

    with Session(engine) as session:
        repository = AuthSessionRepository(session)

        service = AuthSessionService(
            session=session,
            repository=repository,
            idle_expire_days=30,
        )

        created = service.create(
            user_id=admin_id,
            session_type=AuthSessionType.WEB,
        )

        auth_session_id = created.session.id

        service.revoke(
            session_id=auth_session_id,
        )

    with (
        Session(engine) as session,
        pytest.raises(
            InvalidActingAdministratorSessionError,
        ),
    ):
        revoke_admin_user_sessions(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            target_user_id=target_id,
        )


def test_revoked_administrator_session_cannot_create_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")

    auth_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_id,
    )

    with Session(engine) as session:
        AuthSessionService(
            session=session,
            repository=AuthSessionRepository(session),
            idle_expire_days=30,
        ).revoke(session_id=auth_session_id)

    with Session(engine) as session, pytest.raises(InvalidActingAdministratorSessionError):
        create_admin_user(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            data=AdminUserCreateRequest(
                username="shouldnotexist",
                password=TEST_PASSWORD,
            ),
        )

    with Session(engine) as session:
        assert session.scalar(select(User).where(User.username == "shouldnotexist")) is None


def test_revoked_administrator_session_cannot_deactivate_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")
    target_id = get_test_user_id(engine, "regularuser")

    auth_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_id,
    )

    with Session(engine) as session:
        AuthSessionService(
            session=session,
            repository=AuthSessionRepository(session),
            idle_expire_days=30,
        ).revoke(session_id=auth_session_id)

    with Session(engine) as session, pytest.raises(InvalidActingAdministratorSessionError):
        set_admin_user_active(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            target_user_id=target_id,
            is_active=False,
        )

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.is_active is True


def test_revoked_administrator_session_cannot_promote_user(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _client, engine, _ = admin_client

    admin_id = get_test_user_id(engine, "admin")
    target_id = get_test_user_id(engine, "regularuser")

    auth_session_id = create_test_admin_session(
        engine,
        administrator_id=admin_id,
    )

    with Session(engine) as session:
        AuthSessionService(
            session=session,
            repository=AuthSessionRepository(session),
            idle_expire_days=30,
        ).revoke(session_id=auth_session_id)

    with Session(engine) as session, pytest.raises(InvalidActingAdministratorSessionError):
        set_admin_user_privileges(
            session=session,
            administrator_id=admin_id,
            auth_session_id=auth_session_id,
            target_user_id=target_id,
            is_admin=True,
        )

    with Session(engine) as session:
        target = session.get(User, target_id)

        assert target is not None
        assert target.is_admin is False


def test_mobile_admin_can_revoke_sessions_without_origin_or_web_cookie(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    target_id = get_test_user_id(engine, "regularuser")

    # Create a target Mobile session.
    login_mobile(client, "regularuser")

    # Authenticate the acting administrator through Mobile.
    admin_headers = login_mobile(client, "admin")

    # Native Mobile clients do not normally carry Web session cookies.
    assert WEB_SESSION_COOKIE not in client.cookies

    response = client.post(
        f"{ADMIN_USERS_URL}/{target_id}/sessions/revoke",
        headers=admin_headers,
    )

    assert response.status_code == 200, response.text

    assert response.json() == {
        "revoked_count": 1,
    }

# ---------------------------------------------------------------------------
# Instance Settings
# ---------------------------------------------------------------------------


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_requires_authentication(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 401


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_rejects_regular_web_user(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "regularuser")

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 403


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_rejects_regular_mobile_user(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    headers = login_mobile(client, "regularuser")

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 403


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_rejects_invalid_bearer(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers={"Authorization": "Bearer invalid-token"},
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 401


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_invalid_bearer_does_not_fall_back_to_cookie(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers={
            **ORIGIN,
            "Authorization": "Bearer invalid-token",
        },
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 401


@pytest.mark.parametrize("authentication_type", ["web", "mobile"])
@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_rejects_demoted_administrator(
    admin_settings_client,
    authentication_type,
    method,
) -> None:
    client, engine, _ = admin_settings_client

    if authentication_type == "web":
        login_web(client, "admin")
        headers = ORIGIN
    else:
        headers = login_mobile(client, "admin")

    set_user_admin(
        engine,
        username="admin",
        is_admin=False,
    )

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 403


@pytest.mark.parametrize("authentication_type", ["web", "mobile"])
@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_rejects_inactive_administrator(
    admin_settings_client,
    authentication_type,
    method,
) -> None:
    client, engine, _ = admin_settings_client

    if authentication_type == "web":
        login_web(client, "admin")
        headers = ORIGIN
    else:
        headers = login_mobile(client, "admin")

    set_user_active(
        engine,
        username="admin",
        is_active=False,
    )

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 401


@pytest.mark.parametrize("authentication_type", ["web", "mobile"])
@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_rejects_revoked_session(
    admin_settings_client,
    authentication_type,
    method,
) -> None:
    client, engine, _ = admin_settings_client

    if authentication_type == "web":
        login_web(client, "admin")
        headers = ORIGIN
    else:
        headers = login_mobile(client, "admin")

    administrator_id = get_test_user_id(engine, "admin")

    with Session(engine) as session:
        auth_sessions = session.scalars(
            select(AuthSession).where(
                AuthSession.user_id == administrator_id,
            )
        ).all()

        assert auth_sessions

        for auth_session in auth_sessions:
            auth_session.revoked_at = datetime.now(UTC)

        session.commit()

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 401

@pytest.mark.parametrize("authentication_type", ["web", "mobile"])
def test_admin_settings_returns_persistent_configuration(
    admin_settings_client,
    authentication_type,
) -> None:
    client, _, _ = admin_settings_client

    if authentication_type == "web":
        login_web(client, "admin")
        headers = {}
    else:
        headers = login_mobile(client, "admin")

    response = client.get(
        ADMIN_SETTINGS_URL,
        headers=headers,
    )

    assert response.status_code == 200
    assert response.headers["Cache-Control"] == "no-store"

    assert response.json() == {
        "instance_name": "BeenAround",
        "instance_description": None,
        "allow_public_registration": False,
        "created_at": "2020-01-01T12:00:00Z",
        "updated_at": "2020-01-01T12:00:00Z",
    }


def test_admin_settings_returns_customized_configuration(
    admin_settings_client,
) -> None:
    client, engine, _ = admin_settings_client

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.instance_name = "Family Adventures"
        settings.instance_description = "Our travel journal."
        settings.allow_public_registration = True

        session.commit()

    login_web(client, "admin")

    response = client.get(ADMIN_SETTINGS_URL)

    assert response.status_code == 200

    payload = response.json()

    assert payload["instance_name"] == "Family Adventures"
    assert payload["instance_description"] == "Our travel journal."
    assert payload["allow_public_registration"] is True


def test_admin_settings_response_exposes_only_allowed_fields(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.get(ADMIN_SETTINGS_URL)

    assert response.status_code == 200

    assert set(response.json()) == {
        "instance_name",
        "instance_description",
        "allow_public_registration",
        "created_at",
        "updated_at",
    }


def test_admin_settings_response_matches_schema(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.get(ADMIN_SETTINGS_URL)

    assert response.status_code == 200

    settings = InstanceSettingsResponse.model_validate(
        response.json(),
    )

    assert settings.created_at.tzinfo is not None
    assert settings.updated_at.tzinfo is not None


def test_admin_settings_get_preserves_configuration(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    first = client.get(ADMIN_SETTINGS_URL)

    assert first.status_code == 200

    for _ in range(3):
        response = client.get(ADMIN_SETTINGS_URL)

        assert response.status_code == 200
        assert response.json() == first.json()

@pytest.mark.parametrize("authentication_type", ["web", "mobile"])
def test_admin_settings_can_update_configuration(
    admin_settings_client,
    authentication_type,
) -> None:
    client, engine, _ = admin_settings_client

    if authentication_type == "web":
        login_web(client, "admin")
        headers = ORIGIN
    else:
        headers = login_mobile(client, "admin")

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={
            "instance_name": "Family Adventures",
            "instance_description": "Our travel history.",
            "allow_public_registration": True,
        },
    )

    assert response.status_code == 200
    assert response.headers["Cache-Control"] == "no-store"

    payload = response.json()

    assert payload["instance_name"] == "Family Adventures"
    assert payload["instance_description"] == "Our travel history."
    assert payload["allow_public_registration"] is True
    assert payload["created_at"] == "2020-01-01T12:00:00Z"

    assert set(payload) == {
        "instance_name",
        "instance_description",
        "allow_public_registration",
        "created_at",
        "updated_at",
    }

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "Family Adventures"
        assert settings.instance_description == "Our travel history."
        assert settings.allow_public_registration is True

    persisted = client.get(
        ADMIN_SETTINGS_URL,
        headers=headers,
    )

    assert persisted.status_code == 200
    assert persisted.json() == payload


def test_admin_settings_patch_preserves_omitted_fields(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    first = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_description": "Existing description",
            "allow_public_registration": True,
        },
    )

    assert first.status_code == 200

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_name": "Updated name",
        },
    )

    assert response.status_code == 200

    payload = response.json()

    assert payload["instance_name"] == "Updated name"
    assert payload["instance_description"] == "Existing description"
    assert payload["allow_public_registration"] is True


@pytest.mark.parametrize("description", [None, "", "   "])
def test_admin_settings_patch_clears_description(
    admin_settings_client,
    description,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    first = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_description": "Existing description",
        },
    )

    assert first.status_code == 200

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_description": description,
        },
    )

    assert response.status_code == 200
    assert response.json()["instance_description"] is None


def test_admin_settings_patch_can_disable_registration(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    enabled = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"allow_public_registration": True},
    )

    assert enabled.status_code == 200
    assert enabled.json()["allow_public_registration"] is True

    disabled = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"allow_public_registration": False},
    )

    assert disabled.status_code == 200
    assert disabled.json()["allow_public_registration"] is False


def test_admin_settings_patch_normalizes_values(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_name": "  Our Adventures  ",
            "instance_description": "  First\r\nSecond  ",
        },
    )

    assert response.status_code == 200

    assert response.json()["instance_name"] == "Our Adventures"
    assert response.json()["instance_description"] == "First\nSecond"


@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"instance_name": "BeenAround"},
        {"instance_name": "  BeenAround  "},
        {"instance_description": None},
        {"allow_public_registration": False},
        {
            "instance_name": "BeenAround",
            "instance_description": None,
            "allow_public_registration": False,
        },
    ],
)
def test_admin_settings_noop_patch_preserves_timestamps(
    admin_settings_client,
    payload,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    original = client.get(ADMIN_SETTINGS_URL)

    assert original.status_code == 200

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json=payload,
    )

    assert response.status_code == 200
    assert response.json() == original.json()


def test_admin_settings_effective_patch_updates_timestamp(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    original = client.get(ADMIN_SETTINGS_URL)

    assert original.status_code == 200

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"instance_name": "Updated name"},
    )

    assert response.status_code == 200

    before = InstanceSettingsResponse.model_validate(
        original.json(),
    )

    after = InstanceSettingsResponse.model_validate(
        response.json(),
    )

    assert after.created_at == before.created_at
    assert after.updated_at > before.updated_at


@pytest.mark.parametrize(
    "payload",
    [
        {"instance_name": None},
        {"instance_name": ""},
        {"instance_name": "   "},
        {"instance_name": "A" * 101},
        {"instance_name": "First\nSecond"},
        {"instance_name": 123},
        {"instance_description": "A" * 501},
        {"instance_description": 123},
        {"allow_public_registration": None},
        {"allow_public_registration": "true"},
        {"allow_public_registration": 1},
        {"id": 2},
        {"created_at": "2020-01-01T12:00:00Z"},
        {"updated_at": "2020-01-01T12:00:00Z"},
        {"registration_enabled": True},
        {"is_admin": True},
        {"secret_key": "unexpected"},
        {"database_url": "unexpected"},
        {"unknown_setting": "unexpected"},
        {
            "instance_name": "Valid name",
            "allow_public_registration": "invalid",
        },
    ],
)
def test_admin_settings_rejects_invalid_patch_payload(
    admin_settings_client,
    payload,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    original = client.get(ADMIN_SETTINGS_URL)

    assert original.status_code == 200

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json=payload,
    )

    assert response.status_code == 422

    persisted = client.get(ADMIN_SETTINGS_URL)

    assert persisted.status_code == 200
    assert persisted.json() == original.json()


def test_admin_settings_rejects_missing_patch_body(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
    )

    assert response.status_code == 422


def test_admin_settings_rejects_malformed_json(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers={
            **ORIGIN,
            "Content-Type": "application/json",
        },
        content='{"instance_name":',
    )

    assert response.status_code == 422

@pytest.mark.parametrize(
    "headers",
    [
        {},
        {"Origin": "https://untrusted.example"},
        {"Origin": "null"},
        {"Referer": "https://untrusted.example/settings"},
        {
            "Origin": "https://untrusted.example",
            "Referer": "http://testserver/settings",
        },
    ],
)
def test_admin_settings_web_patch_requires_trusted_origin(
    admin_settings_client,
    headers,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    original = client.get(ADMIN_SETTINGS_URL)

    assert original.status_code == 200

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={
            "instance_name": "Unauthorized origin",
            "allow_public_registration": True,
        },
    )

    assert response.status_code == 403

    persisted = client.get(ADMIN_SETTINGS_URL)

    assert persisted.status_code == 200
    assert persisted.json() == original.json()


def test_admin_settings_web_patch_accepts_trusted_referer(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers={
            "Referer": "http://testserver/settings",
        },
        json={
            "instance_name": "Trusted request",
        },
    )

    assert response.status_code == 200
    assert response.json()["instance_name"] == "Trusted request"


def test_admin_settings_mobile_patch_does_not_require_origin(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    headers = login_mobile(client, "admin")

    assert WEB_SESSION_COOKIE not in client.cookies

    response = client.patch(
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={
            "instance_name": "Mobile update",
        },
    )

    assert response.status_code == 200
    assert response.json()["instance_name"] == "Mobile update"


@pytest.mark.parametrize(
    ("error_type", "expected_status", "expected_detail"),
    [
        (
            InvalidActingAdministratorSessionError,
            401,
            "Authentication required.",
        ),
        (
            InvalidActingAdministratorError,
            403,
            "Administrator access is no longer valid.",
        ),
        (
            InstanceSettingsUnavailableError,
            503,
            "Instance settings are temporarily unavailable.",
        ),
    ],
)
def test_admin_settings_patch_translates_service_errors(
    admin_settings_client,
    error_type,
    expected_status,
    expected_detail,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    with patch(
        "app.api.admin.apply_instance_settings",
        side_effect=error_type("Internal implementation details"),
    ):
        response = client.patch(
            ADMIN_SETTINGS_URL,
            headers=ORIGIN,
            json={"instance_name": "Updated name"},
        )

    assert response.status_code == expected_status

    assert response.json() == {
        "detail": expected_detail,
    }

    assert response.headers["Cache-Control"] == "no-store"

    assert "Internal implementation details" not in response.text


def test_admin_settings_get_translates_service_errors(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "admin")

    with patch(
        "app.api.admin.collect_instance_settings",
        side_effect=InstanceSettingsUnavailableError(
            "Internal database details",
        ),
    ):
        response = client.get(ADMIN_SETTINGS_URL)

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Instance settings are temporarily unavailable.",
    }

    assert response.headers["Cache-Control"] == "no-store"
    assert "Internal database details" not in response.text


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_missing_configuration_returns_503(
    admin_settings_client,
    method,
) -> None:
    client, engine, _ = admin_settings_client

    login_web(client, "admin")

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        session.delete(settings)
        session.commit()

    response = client.request(
        method,
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={} if method == "PATCH" else None,
    )

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Instance settings are temporarily unavailable.",
    }

    assert response.headers["Cache-Control"] == "no-store"

    with Session(engine) as session:
        assert session.get(InstanceSettings, 1) is None


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_does_not_access_service_without_authentication(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    service = (
        "app.api.admin.collect_instance_settings"
        if method == "GET"
        else "app.api.admin.apply_instance_settings"
    )

    with patch(service) as mocked_service:
        response = client.request(
            method,
            ADMIN_SETTINGS_URL,
            json={} if method == "PATCH" else None,
        )

    assert response.status_code == 401

    mocked_service.assert_not_called()


@pytest.mark.parametrize("method", ["GET", "PATCH"])
def test_admin_settings_does_not_access_service_for_regular_user(
    admin_settings_client,
    method,
) -> None:
    client, _, _ = admin_settings_client

    login_web(client, "regularuser")

    service = (
        "app.api.admin.collect_instance_settings"
        if method == "GET"
        else "app.api.admin.apply_instance_settings"
    )

    with patch(service) as mocked_service:
        response = client.request(
            method,
            ADMIN_SETTINGS_URL,
            headers=ORIGIN,
            json={} if method == "PATCH" else None,
        )

    assert response.status_code == 403

    mocked_service.assert_not_called()


def test_admin_settings_openapi_contract(
    admin_settings_client,
) -> None:
    client, _, _ = admin_settings_client

    response = client.get("/openapi.json")

    assert response.status_code == 200

    document = response.json()

    operations = document["paths"][ADMIN_SETTINGS_URL]

    assert set(operations) == {"get", "patch"}

    get_operation = operations["get"]
    patch_operation = operations["patch"]

    assert "Administration" in get_operation["tags"]
    assert "Administration" in patch_operation["tags"]

    assert {"200", "401", "403", "503"}.issubset(
        get_operation["responses"],
    )

    assert {"200", "401", "403", "422", "503"}.issubset(
        patch_operation["responses"],
    )

    request_schema = patch_operation["requestBody"]["content"][
        "application/json"
    ]["schema"]

    assert request_schema["$ref"] == (
        "#/components/schemas/InstanceSettingsUpdateRequest"
    )

    for operation in (get_operation, patch_operation):
        response_schema = operation["responses"]["200"]["content"][
            "application/json"
        ]["schema"]

        assert response_schema["$ref"] == (
            "#/components/schemas/InstanceSettingsResponse"
        )

@pytest.mark.parametrize(
    "allow_public_registration",
    [True, False],
)
def test_admin_creation_is_independent_of_registration_policy(
    admin_client: tuple[TestClient, Engine, Settings],
    allow_public_registration: bool,
) -> None:
    client, engine, _ = admin_client

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        if settings is None:
            settings = InstanceSettings(
                id=1,
                instance_name="BeenAround",
                allow_public_registration=allow_public_registration,
            )

            session.add(settings)

        else:
            settings.allow_public_registration = (
                allow_public_registration
            )

        session.commit()

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        json={
            "username": "managed_user",
            "email": "managed@example.com",
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 201

    body = response.json()

    assert body["username"] == "managed_user"
    assert body["is_active"] is True
    assert body["is_admin"] is False


@pytest.mark.parametrize(
    ("username", "email"),
    [
        ("regularuser", "new@example.com"),
        ("new_user", "regular@example.com"),
    ],
)
def test_admin_creation_translates_shared_identity_conflicts(
    admin_client: tuple[TestClient, Engine, Settings],
    username: str,
    email: str,
) -> None:
    _, engine, _ = admin_client

    administrator_id = get_test_user_id(engine, "admin")

    auth_session_id = create_test_admin_session(
        engine,
        administrator_id=administrator_id,
    )

    with Session(engine) as session:
        with pytest.raises(AdminUserAlreadyExistsError):
            create_admin_user(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                data=AdminUserCreateRequest(
                    username=username,
                    email=email,
                    password=TEST_PASSWORD,
                ),
            )

        assert session.is_active is True
        assert not session.in_transaction()

    with Session(engine) as session:
        count = session.scalar(
            select(func.count()).select_from(User)
        )

        assert count == 2


def test_admin_creation_propagates_unexpected_integrity_failure(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    _, engine, _ = admin_client

    administrator_id = get_test_user_id(engine, "admin")

    auth_session_id = create_test_admin_session(
        engine,
        administrator_id=administrator_id,
    )

    with engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_admin_user_creation
                BEFORE INSERT ON users
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'Administrative creation rejected by test'
                    );
                END
                """
            )
        )

    with Session(engine) as session:
        with pytest.raises(IntegrityError):
            create_admin_user(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                data=AdminUserCreateRequest(
                    username="new_user",
                    password=TEST_PASSWORD,
                ),
            )

        assert session.is_active is True
        assert not session.in_transaction()

    with Session(engine) as session:
        count = session.scalar(
            select(func.count()).select_from(User)
        )

        assert count == 2

        administrator = session.get(
            User,
            administrator_id,
        )

        auth_session = session.get(
            AuthSession,
            auth_session_id,
        )

        assert administrator is not None
        assert administrator.is_admin is True
        assert administrator.is_active is True

        assert auth_session is not None
        assert auth_session.revoked_at is None


def test_admin_creation_does_not_create_target_authentication_session(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = admin_client

    login_web(client, "admin")

    response = client.post(
        ADMIN_USERS_URL,
        json={
            "username": "new_user",
            "password": TEST_PASSWORD,
        },
        headers=ORIGIN,
    )

    assert response.status_code == 201

    user_id = UUID(response.json()["id"])

    with Session(engine) as session:
        count = session.scalar(
            select(func.count())
            .select_from(AuthSession)
            .where(AuthSession.user_id == user_id)
        )

        assert count == 0

@pytest.mark.parametrize(
    "authentication_type",
    ["web", "mobile"],
)

def test_admin_overview_uses_persisted_instance_name(
    admin_settings_client: tuple[TestClient, Engine, Settings],
    authentication_type: str,
) -> None:
    client, engine, settings = admin_settings_client

    with Session(engine) as session:
        instance_settings = session.get(InstanceSettings, 1)

        assert instance_settings is not None

        instance_settings.instance_name = "Our Travel Adventures"

        session.commit()

    if authentication_type == "web":
        login_web(client, "admin")
        headers = {}

    else:
        headers = login_mobile(client, "admin")

    response = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"

    application = response.json()["application"]

    assert application["name"] == "Our Travel Adventures"
    assert application["name"] != settings.app_name
    assert application["environment"] == settings.environment


@pytest.mark.parametrize(
    "authentication_type",
    ["web", "mobile"],
)
def test_admin_overview_reflects_instance_settings_api_updates(
    admin_settings_client: tuple[TestClient, Engine, Settings],
    authentication_type: str,
) -> None:
    client, _, _ = admin_settings_client

    if authentication_type == "web":
        login_web(client, "admin")
        headers = ORIGIN

    else:
        headers = login_mobile(client, "admin")

    original = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert original.status_code == 200
    assert original.json()["application"]["name"] == "BeenAround"

    updated = client.patch(
        ADMIN_SETTINGS_URL,
        headers=headers,
        json={
            "instance_name": "Exploring the World",
            "instance_description": "Our personal travel history.",
        },
    )

    assert updated.status_code == 200

    assert (
        updated.json()["instance_name"]
        == "Exploring the World"
    )

    overview = client.get(
        ADMIN_OVERVIEW_URL,
        headers=headers,
    )

    assert overview.status_code == 200
    assert overview.headers["cache-control"] == "no-store"

    application = overview.json()["application"]

    assert application["name"] == "Exploring the World"

    assert (
        application["version"]
        == original.json()["application"]["version"]
    )

    assert (
        application["environment"]
        == original.json()["application"]["environment"]
    )

    public_info = client.get("/api/v1/instance")

    assert public_info.status_code == 200

    assert (
        public_info.json()["instance_name"]
        == application["name"]
    )


def test_admin_overview_uses_deployment_name_when_settings_are_missing(
    admin_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, settings = admin_client

    login_web(client, "admin")

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"

    body = response.json()

    assert body["application"]["name"] == settings.app_name
    assert body["health"]["database"] == "operational"

    assert body["users"] is not None
    assert body["sessions"] is not None
    assert body["travel_records"] is not None

    with Session(engine) as session:
        assert session.get(InstanceSettings, 1) is None


def test_admin_overview_preserves_diagnostics_when_settings_table_is_missing(
    admin_settings_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, settings = admin_settings_client

    login_web(client, "admin")

    InstanceSettings.__table__.drop(bind=engine)

    response = client.get(ADMIN_OVERVIEW_URL)

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"

    body = response.json()

    assert body["application"]["name"] == settings.app_name
    assert body["health"]["database"] == "operational"

    assert body["users"] is not None
    assert body["sessions"] is not None
    assert body["travel_records"] is not None

    public_info = client.get("/api/v1/instance")

    assert public_info.status_code == 503

    admin_settings = client.get(ADMIN_SETTINGS_URL)

    assert admin_settings.status_code == 503


def test_admin_overview_instance_name_does_not_change_openapi_title(
    admin_settings_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = admin_settings_client

    original = client.get("/openapi.json")

    assert original.status_code == 200

    original_title = original.json()["info"]["title"]

    login_web(client, "admin")

    updated = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_name": "Custom Travel Instance",
        },
    )

    assert updated.status_code == 200

    overview = client.get(ADMIN_OVERVIEW_URL)

    assert overview.status_code == 200

    assert (
        overview.json()["application"]["name"]
        == "Custom Travel Instance"
    )

    openapi = client.get("/openapi.json")

    assert openapi.status_code == 200
    assert openapi.json()["info"]["title"] == original_title