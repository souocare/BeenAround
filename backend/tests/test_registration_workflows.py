"""End-to-end integration tests for public registration workflows."""

from collections.abc import Generator
from contextlib import ExitStack
from dataclasses import dataclass
from pathlib import Path
from uuid import UUID

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.auth_constants import WEB_SESSION_COOKIE
from app.core.config import Settings, get_settings
from app.core.security import verify_password
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.auth_session import AuthSession
from app.models.instance_settings import InstanceSettings
from app.models.user import User

API_PREFIX = "/api/v1"

REGISTRATION_ENDPOINT = f"{API_PREFIX}/auth/register"
INSTANCE_ENDPOINT = f"{API_PREFIX}/instance"
SETUP_ENDPOINT = f"{API_PREFIX}/setup"
SETUP_STATUS_ENDPOINT = f"{API_PREFIX}/setup/status"
ADMIN_SETTINGS_ENDPOINT = f"{API_PREFIX}/admin/settings"

WEB_LOGIN_ENDPOINT = f"{API_PREFIX}/auth/login"
WEB_ME_ENDPOINT = f"{API_PREFIX}/auth/me"

MOBILE_LOGIN_ENDPOINT = f"{API_PREFIX}/auth/mobile/login"
MOBILE_ME_ENDPOINT = f"{API_PREFIX}/auth/mobile/me"

ADMIN_USERNAME = "administrator"
ADMIN_PASSWORD = "administrator-test-password-123"

USER_USERNAME = "traveluser"
USER_EMAIL = "traveler@example.com"
USER_PASSWORD = "travel-user-test-password-123"

ORIGIN_HEADERS = {
    "Origin": "http://testserver",
}

TEST_SECRET_KEY = "beenaround-test-secret-key-32-bytes-minimum"


@dataclass(frozen=True, slots=True)
class RegistrationEnvironment:
    """Independent HTTP clients sharing an isolated application."""

    administrator: TestClient
    anonymous: TestClient
    traveler: TestClient
    engine: Engine
    settings: Settings


@pytest.fixture
def registration_environment(
    tmp_path: Path,
) -> Generator[RegistrationEnvironment, None, None]:
    """Start an uninitialized instance with default persisted settings."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'registration_workflows.db'}",
    )

    try:
        Base.metadata.create_all(engine)

        with Session(engine) as session:
            session.add(
                InstanceSettings(
                    id=1,
                    instance_name="BeenAround",
                    instance_description=None,
                    allow_public_registration=False,
                ),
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
            with Session(
                engine,
                autoflush=False,
                expire_on_commit=False,
            ) as session:
                yield session

        app.dependency_overrides[get_db] = override_get_db
        app.dependency_overrides[get_settings] = lambda: settings

        try:
            with ExitStack() as stack:
                administrator = stack.enter_context(TestClient(app))
                anonymous = stack.enter_context(TestClient(app))
                traveler = stack.enter_context(TestClient(app))

                yield RegistrationEnvironment(
                    administrator=administrator,
                    anonymous=anonymous,
                    traveler=traveler,
                    engine=engine,
                    settings=settings,
                )

        finally:
            app.dependency_overrides.clear()

    finally:
        engine.dispose()


def registration_payload(**overrides) -> dict:
    """Return a valid public registration request."""

    return {
        "username": USER_USERNAME,
        "email": USER_EMAIL,
        "display_name": "Travel User",
        "password": USER_PASSWORD,
        **overrides,
    }


def count_users(engine: Engine) -> int:
    """Count persisted user accounts."""

    with Session(engine) as session:
        return (
            session.scalar(
                select(func.count()).select_from(User),
            )
            or 0
        )


def count_auth_sessions(engine: Engine) -> int:
    """Count persisted authentication sessions."""

    with Session(engine) as session:
        return (
            session.scalar(
                select(func.count()).select_from(AuthSession),
            )
            or 0
        )


def complete_initial_setup(
    environment: RegistrationEnvironment,
) -> UUID:
    """Create the initial administrator through the public Setup API."""

    response = environment.anonymous.post(
        SETUP_ENDPOINT,
        json={
            "username": ADMIN_USERNAME,
            "email": "administrator@example.com",
            "display_name": "Administrator",
            "password": ADMIN_PASSWORD,
        },
    )

    assert response.status_code == 201
    assert response.json()["is_admin"] is True

    return UUID(response.json()["id"])


def login_administrator(
    environment: RegistrationEnvironment,
) -> None:
    """Authenticate the initial administrator through Web login."""

    response = environment.administrator.post(
        WEB_LOGIN_ENDPOINT,
        headers=ORIGIN_HEADERS,
        json={
            "login": ADMIN_USERNAME,
            "password": ADMIN_PASSWORD,
        },
    )

    assert response.status_code == 200
    assert response.json()["user"]["is_admin"] is True


def set_registration_policy(
    environment: RegistrationEnvironment,
    *,
    enabled: bool,
) -> None:
    """Change registration availability through the administrative API."""

    response = environment.administrator.patch(
        ADMIN_SETTINGS_ENDPOINT,
        headers=ORIGIN_HEADERS,
        json={
            "allow_public_registration": enabled,
        },
    )

    assert response.status_code == 200
    assert response.json()["allow_public_registration"] is enabled


def assert_registration_availability(
    environment: RegistrationEnvironment,
    *,
    enabled: bool,
) -> None:
    """Verify effective registration availability through public information."""

    response = environment.anonymous.get(INSTANCE_ENDPOINT)

    assert response.status_code == 200
    assert response.json()["registration_enabled"] is enabled
    assert response.headers["cache-control"] == "no-store"


@pytest.fixture
def initialized_environment(
    registration_environment: RegistrationEnvironment,
) -> RegistrationEnvironment:
    """Provide an initialized instance with public registration enabled."""

    complete_initial_setup(registration_environment)
    login_administrator(registration_environment)

    set_registration_policy(
        registration_environment,
        enabled=True,
    )

    return registration_environment


def test_complete_instance_registration_lifecycle(
    registration_environment: RegistrationEnvironment,
) -> None:
    environment = registration_environment

    setup_status = environment.anonymous.get(SETUP_STATUS_ENDPOINT)

    assert setup_status.status_code == 200
    assert setup_status.json()["setup_required"] is True

    assert_registration_availability(
        environment,
        enabled=False,
    )

    rejected = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert rejected.status_code == 403
    assert count_users(environment.engine) == 0
    assert count_auth_sessions(environment.engine) == 0

    administrator_id = complete_initial_setup(environment)

    setup_status = environment.anonymous.get(SETUP_STATUS_ENDPOINT)

    assert setup_status.status_code == 200
    assert setup_status.json()["setup_required"] is False

    assert count_users(environment.engine) == 1
    assert count_auth_sessions(environment.engine) == 0

    assert_registration_availability(
        environment,
        enabled=False,
    )

    login_administrator(environment)

    assert count_auth_sessions(environment.engine) == 1

    set_registration_policy(
        environment,
        enabled=True,
    )

    assert_registration_availability(
        environment,
        enabled=True,
    )

    registered = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert registered.status_code == 201
    assert "set-cookie" not in registered.headers

    traveler_id = UUID(registered.json()["id"])

    assert traveler_id != administrator_id
    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1

    assert environment.anonymous.get(WEB_ME_ENDPOINT).status_code == 401

    logged_in = environment.traveler.post(
        WEB_LOGIN_ENDPOINT,
        json={
            "login": USER_USERNAME,
            "password": USER_PASSWORD,
        },
    )

    assert logged_in.status_code == 200
    assert logged_in.json()["user"]["id"] == str(traveler_id)
    assert logged_in.json()["user"]["is_admin"] is False

    assert count_auth_sessions(environment.engine) == 2

    forbidden = environment.traveler.get(ADMIN_SETTINGS_ENDPOINT)

    assert forbidden.status_code == 403

    forbidden_update = environment.traveler.patch(
        ADMIN_SETTINGS_ENDPOINT,
        headers=ORIGIN_HEADERS,
        json={
            "allow_public_registration": False,
        },
    )

    assert forbidden_update.status_code == 403

    assert_registration_availability(
        environment,
        enabled=True,
    )

    set_registration_policy(
        environment,
        enabled=False,
    )

    assert_registration_availability(
        environment,
        enabled=False,
    )

    rejected = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(
            username="anotheruser",
            email="another@example.com",
        ),
    )

    assert rejected.status_code == 403

    existing_session = environment.traveler.get(WEB_ME_ENDPOINT)

    assert existing_session.status_code == 200
    assert existing_session.json()["id"] == str(traveler_id)

    logout = environment.traveler.post(
        f"{API_PREFIX}/auth/logout",
        headers=ORIGIN_HEADERS,
    )

    assert logout.status_code == 204

    assert environment.traveler.get(WEB_ME_ENDPOINT).status_code == 401

    login_again = environment.traveler.post(
        WEB_LOGIN_ENDPOINT,
        json={
            "login": USER_USERNAME,
            "password": USER_PASSWORD,
        },
    )

    assert login_again.status_code == 200
    assert login_again.json()["user"]["id"] == str(traveler_id)

    assert count_users(environment.engine) == 2

    with Session(environment.engine) as session:
        administrator = session.get(User, administrator_id)
        traveler = session.get(User, traveler_id)
        settings = session.get(InstanceSettings, 1)

        assert administrator is not None
        assert administrator.is_admin is True
        assert administrator.is_active is True

        assert traveler is not None
        assert traveler.is_admin is False
        assert traveler.is_active is True

        assert settings is not None
        assert settings.allow_public_registration is False


@pytest.mark.parametrize(
    ("login_endpoint", "me_endpoint"),
    [
        (WEB_LOGIN_ENDPOINT, WEB_ME_ENDPOINT),
        (MOBILE_LOGIN_ENDPOINT, MOBILE_ME_ENDPOINT),
    ],
    ids=["web", "mobile"],
)
@pytest.mark.parametrize(
    "login_identifier",
    [
        USER_USERNAME,
        USER_EMAIL,
        "  TRAVELUSER  ",
        "  TRAVELER@EXAMPLE.COM  ",
    ],
    ids=[
        "username",
        "email",
        "normalized-username",
        "normalized-email",
    ],
)
def test_registered_account_supports_existing_authentication(
    initialized_environment: RegistrationEnvironment,
    login_endpoint: str,
    me_endpoint: str,
    login_identifier: str,
) -> None:
    environment = initialized_environment

    registration = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert registration.status_code == 201

    registered_id = registration.json()["id"]

    response = environment.traveler.post(
        login_endpoint,
        json={
            "login": login_identifier,
            "password": USER_PASSWORD,
        },
    )

    assert response.status_code == 200

    body = response.json()

    assert body["user"]["id"] == registered_id
    assert body["user"]["username"] == USER_USERNAME
    assert body["user"]["is_admin"] is False

    headers = {}

    if login_endpoint == MOBILE_LOGIN_ENDPOINT:
        assert body["access_token"]
        assert body["refresh_token"]
        assert "set-cookie" not in response.headers

        headers["Authorization"] = f"Bearer {body['access_token']}"

    else:
        assert WEB_SESSION_COOKIE in environment.traveler.cookies
        assert "access_token" not in body
        assert "refresh_token" not in body

    authenticated = environment.traveler.get(
        me_endpoint,
        headers=headers,
    )

    assert authenticated.status_code == 200
    assert authenticated.json()["id"] == registered_id

    forbidden = environment.traveler.get(
        ADMIN_SETTINGS_ENDPOINT,
        headers=headers,
    )

    assert forbidden.status_code == 403

    forbidden_update = environment.traveler.patch(
        ADMIN_SETTINGS_ENDPOINT,
        headers={
            **headers,
            **ORIGIN_HEADERS,
        },
        json={
            "allow_public_registration": False,
        },
    )

    assert forbidden_update.status_code == 403

    assert_registration_availability(
        environment,
        enabled=True,
    )

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 2


def test_registration_does_not_require_mobile_secret_key(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    environment.settings.secret_key = None

    response = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert "set-cookie" not in response.headers

    web_login = environment.traveler.post(
        WEB_LOGIN_ENDPOINT,
        json={
            "login": USER_USERNAME,
            "password": USER_PASSWORD,
        },
    )

    assert web_login.status_code == 200

    mobile_login = environment.anonymous.post(
        MOBILE_LOGIN_ENDPOINT,
        json={
            "login": USER_USERNAME,
            "password": USER_PASSWORD,
        },
    )

    assert mobile_login.status_code == 503

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 2


def test_registration_ignores_invalid_bearer_credentials(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    response = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        headers={
            "Authorization": "Bearer invalid-access-token",
        },
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert "set-cookie" not in response.headers

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1


def test_registration_preserves_existing_web_session(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    original_cookie = environment.administrator.cookies.get(
        WEB_SESSION_COOKIE,
    )

    assert original_cookie is not None

    original_identity = environment.administrator.get(WEB_ME_ENDPOINT)

    assert original_identity.status_code == 200
    assert original_identity.json()["is_admin"] is True

    response = environment.administrator.post(
        REGISTRATION_ENDPOINT,
        headers=ORIGIN_HEADERS,
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert "set-cookie" not in response.headers

    assert environment.administrator.cookies.get(WEB_SESSION_COOKIE) == original_cookie

    current_identity = environment.administrator.get(WEB_ME_ENDPOINT)

    assert current_identity.status_code == 200
    assert current_identity.json() == original_identity.json()

    assert current_identity.json()["id"] != response.json()["id"]

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1


def test_registration_preserves_existing_mobile_session(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    login = environment.anonymous.post(
        MOBILE_LOGIN_ENDPOINT,
        json={
            "login": ADMIN_USERNAME,
            "password": ADMIN_PASSWORD,
        },
    )

    assert login.status_code == 200

    headers = {
        "Authorization": f"Bearer {login.json()['access_token']}",
    }

    original_identity = environment.anonymous.get(
        MOBILE_ME_ENDPOINT,
        headers=headers,
    )

    assert original_identity.status_code == 200
    assert original_identity.json()["is_admin"] is True

    with Session(environment.engine) as session:
        original_sessions = {
            item.id: (
                item.user_id,
                item.credential_hash,
                item.revoked_at,
                item.expires_at,
            )
            for item in session.scalars(select(AuthSession))
        }

    response = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        headers=headers,
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert "set-cookie" not in response.headers

    assert "access_token" not in response.json()
    assert "refresh_token" not in response.json()

    with Session(environment.engine) as session:
        current_sessions = {
            item.id: (
                item.user_id,
                item.credential_hash,
                item.revoked_at,
                item.expires_at,
            )
            for item in session.scalars(select(AuthSession))
        }

    assert current_sessions == original_sessions

    current_identity = environment.anonymous.get(
        MOBILE_ME_ENDPOINT,
        headers=headers,
    )

    assert current_identity.status_code == 200
    assert current_identity.json() == original_identity.json()

    assert current_identity.json()["id"] != response.json()["id"]

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 2


@pytest.mark.parametrize(
    "headers",
    [
        {"Origin": "https://untrusted.example.com"},
        {},
    ],
    ids=[
        "untrusted-origin",
        "missing-origin",
    ],
)
def test_registration_with_web_cookie_requires_valid_origin(
    initialized_environment: RegistrationEnvironment,
    headers: dict[str, str],
) -> None:
    environment = initialized_environment

    assert WEB_SESSION_COOKIE in environment.administrator.cookies

    response = environment.administrator.post(
        REGISTRATION_ENDPOINT,
        headers=headers,
        json=registration_payload(),
    )

    assert response.status_code == 403

    assert response.json() == {
        "detail": "Invalid request origin.",
    }

    assert "set-cookie" not in response.headers

    assert count_users(environment.engine) == 1
    assert count_auth_sessions(environment.engine) == 1


@pytest.mark.parametrize(
    "headers",
    [
        {"Origin": "http://testserver"},
        {"Referer": "http://testserver/register"},
    ],
    ids=[
        "trusted-origin",
        "trusted-referer",
    ],
)
def test_registration_with_web_cookie_accepts_valid_origin(
    initialized_environment: RegistrationEnvironment,
    headers: dict[str, str],
) -> None:
    environment = initialized_environment

    response = environment.administrator.post(
        REGISTRATION_ENDPOINT,
        headers=headers,
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert "set-cookie" not in response.headers

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1


def test_registration_without_cookie_is_not_blocked_by_csrf(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    assert WEB_SESSION_COOKIE not in environment.anonymous.cookies

    response = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        headers={
            "Origin": "https://external.example.com",
        },
        json=registration_payload(),
    )

    assert response.status_code == 201
    assert "set-cookie" not in response.headers

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1


def test_enabled_registration_policy_still_requires_initial_setup(
    registration_environment: RegistrationEnvironment,
) -> None:
    environment = registration_environment

    with Session(environment.engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.allow_public_registration = True

        session.commit()

    assert_registration_availability(
        environment,
        enabled=False,
    )

    rejected = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert rejected.status_code == 403
    assert count_users(environment.engine) == 0

    administrator_id = complete_initial_setup(environment)

    assert_registration_availability(
        environment,
        enabled=True,
    )

    accepted = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert accepted.status_code == 201

    with Session(environment.engine) as session:
        administrator = session.get(User, administrator_id)
        traveler = session.get(
            User,
            UUID(accepted.json()["id"]),
        )

        assert administrator is not None
        assert administrator.is_admin is True

        assert traveler is not None
        assert traveler.is_admin is False

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 0


@pytest.mark.parametrize(
    "overrides",
    [
        {"username": "inactiveuser"},
        {"email": "inactive@example.com"},
    ],
    ids=[
        "inactive-username",
        "inactive-email",
    ],
)
def test_registration_rejects_identities_owned_by_inactive_accounts(
    initialized_environment: RegistrationEnvironment,
    overrides: dict,
) -> None:
    environment = initialized_environment

    with Session(environment.engine) as session:
        session.add(
            User(
                username="inactiveuser",
                email="inactive@example.com",
                display_name="Inactive User",
                password_hash="existing-inactive-user-hash",
                is_active=False,
                is_admin=False,
            ),
        )

        session.commit()

    response = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(**overrides),
    )

    assert response.status_code == 409

    assert response.json() == {
        "detail": "Username or email already exists.",
    }

    assert response.headers["cache-control"] == "no-store"

    with Session(environment.engine) as session:
        inactive = session.scalar(
            select(User).where(
                User.username == "inactiveuser",
            ),
        )

        assert inactive is not None
        assert inactive.is_active is False
        assert inactive.email == "inactive@example.com"
        assert inactive.password_hash == "existing-inactive-user-hash"

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1


def test_registration_recovers_after_real_database_write_failure(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    with environment.engine.begin() as connection:
        connection.exec_driver_sql(
            """
            CREATE TRIGGER reject_registration_insert
            BEFORE INSERT ON users
            BEGIN
                SELECT RAISE(
                    ABORT,
                    'sensitive internal registration failure'
                );
            END
            """,
        )

    try:
        response = environment.anonymous.post(
            REGISTRATION_ENDPOINT,
            json=registration_payload(),
        )

        assert response.status_code == 503

        assert response.json() == {
            "detail": "Public registration is temporarily unavailable.",
        }

        assert response.headers["cache-control"] == "no-store"
        assert "set-cookie" not in response.headers

        assert "sensitive internal registration failure" not in response.text

        assert count_users(environment.engine) == 1
        assert count_auth_sessions(environment.engine) == 1

    finally:
        with environment.engine.begin() as connection:
            connection.exec_driver_sql(
                "DROP TRIGGER reject_registration_insert",
            )

    recovered = environment.anonymous.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert recovered.status_code == 201

    with Session(environment.engine) as session:
        traveler = session.get(
            User,
            UUID(recovered.json()["id"]),
        )

        assert traveler is not None
        assert traveler.is_active is True
        assert traveler.is_admin is False

        assert verify_password(
            USER_PASSWORD,
            traveler.password_hash,
        )

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 1


def test_registration_policy_can_be_changed_by_mobile_administrator(
    initialized_environment: RegistrationEnvironment,
) -> None:
    environment = initialized_environment

    login = environment.anonymous.post(
        MOBILE_LOGIN_ENDPOINT,
        json={
            "login": ADMIN_USERNAME,
            "password": ADMIN_PASSWORD,
        },
    )

    assert login.status_code == 200

    headers = {
        "Authorization": f"Bearer {login.json()['access_token']}",
    }

    disabled = environment.anonymous.patch(
        ADMIN_SETTINGS_ENDPOINT,
        headers=headers,
        json={
            "allow_public_registration": False,
        },
    )

    assert disabled.status_code == 200
    assert disabled.json()["allow_public_registration"] is False

    assert_registration_availability(
        environment,
        enabled=False,
    )

    rejected = environment.traveler.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert rejected.status_code == 403

    enabled = environment.anonymous.patch(
        ADMIN_SETTINGS_ENDPOINT,
        headers=headers,
        json={
            "allow_public_registration": True,
        },
    )

    assert enabled.status_code == 200
    assert enabled.json()["allow_public_registration"] is True

    assert_registration_availability(
        environment,
        enabled=True,
    )

    registered = environment.traveler.post(
        REGISTRATION_ENDPOINT,
        json=registration_payload(),
    )

    assert registered.status_code == 201
    assert "set-cookie" not in registered.headers

    assert count_users(environment.engine) == 2
    assert count_auth_sessions(environment.engine) == 2
