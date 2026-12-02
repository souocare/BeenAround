"""Integration tests for public instance information."""

from collections.abc import Generator
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import event
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.auth_constants import WEB_SESSION_COOKIE
from app.core.config import Settings, get_settings
from app.core.version import get_application_version
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.schemas.instance_settings import PublicInstanceInfoResponse
from app.services.instance_settings import InstanceSettingsUnavailableError

INSTANCE_URL = "/api/v1/instance"
ADMIN_SETTINGS_URL = "/api/v1/admin/settings"
SETUP_URL = "/api/v1/setup"
SETUP_STATUS_URL = "/api/v1/setup/status"
LOGIN_URL = "/api/v1/auth/login"

ORIGIN = {"Origin": "http://testserver"}

TEST_PASSWORD = "correct-password-123"

ORIGINAL_TIMESTAMP = datetime(
    2020,
    1,
    1,
    12,
    0,
    tzinfo=UTC,
)


@pytest.fixture
def instance_client(
    tmp_path: Path,
) -> Generator[tuple[TestClient, Engine, Settings], None, None]:
    """Provide an isolated installation before initial setup."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'instance_api.db'}")

    Base.metadata.create_all(engine)

    with Session(engine) as session:
        session.add(
            InstanceSettings(
                id=1,
                instance_name="BeenAround",
                instance_description=None,
                allow_public_registration=False,
                created_at=ORIGINAL_TIMESTAMP,
                updated_at=ORIGINAL_TIMESTAMP,
            )
        )

        session.commit()

    settings = Settings(
        _env_file=None,
        app_name="Deployment Application Name",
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
            yield client, engine, settings

    finally:
        app.dependency_overrides.clear()
        engine.dispose()


def configure_instance(
    engine: Engine,
    *,
    instance_name: str = "BeenAround",
    instance_description: str | None = None,
    allow_public_registration: bool = False,
) -> None:
    """Configure the persistent instance settings directly."""

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.instance_name = instance_name
        settings.instance_description = instance_description
        settings.allow_public_registration = allow_public_registration

        session.commit()


def create_existing_account(
    engine: Engine,
    *,
    is_active: bool = True,
    is_admin: bool = True,
) -> None:
    """Represent an installation where initial setup has completed."""

    with Session(engine) as session:
        session.add(
            User(
                username="existing_account",
                password_hash="test-password-hash",
                is_active=is_active,
                is_admin=is_admin,
            )
        )

        session.commit()


def complete_setup(client: TestClient) -> None:
    """Complete initial setup through the real HTTP endpoint."""

    response = client.post(
        SETUP_URL,
        headers=ORIGIN,
        json={
            "username": "admin",
            "display_name": "Administrator",
            "email": "admin@example.com",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 201, response.text


def login_administrator(client: TestClient) -> None:
    """Authenticate the administrator created during initial setup."""

    response = client.post(
        LOGIN_URL,
        headers=ORIGIN,
        json={
            "login": "admin",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200, response.text


# ---------------------------------------------------------------------------
# Public access and response contracts
# ---------------------------------------------------------------------------


def test_instance_info_is_public(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    assert not client.cookies

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200

    assert response.json() == {
        "instance_name": "BeenAround",
        "instance_description": None,
        "registration_enabled": False,
        "server_version": get_application_version(),
        "api_version": "v1",
    }


def test_instance_info_disables_caching(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert response.headers["Cache-Control"] == "no-store"


def test_instance_info_uses_persistent_name(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, settings = instance_client

    configure_instance(
        engine,
        instance_name="Family Adventures",
        instance_description="Our travel journal.",
    )

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200

    assert response.json()["instance_name"] == "Family Adventures"

    assert response.json()["instance_description"] == "Our travel journal."

    assert response.json()["instance_name"] != settings.app_name


def test_instance_info_supports_unicode_and_multiline_description(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    configure_instance(
        engine,
        instance_name="As nossas aventuras 🌍",
        instance_description="Portugal\n日本\nEspaña",
    )

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200

    assert response.json()["instance_name"] == "As nossas aventuras 🌍"

    assert response.json()["instance_description"] == "Portugal\n日本\nEspaña"


def test_instance_info_exposes_only_public_fields(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    configure_instance(
        engine,
        instance_name="Private installation",
        instance_description="Public description",
        allow_public_registration=True,
    )

    create_existing_account(engine)

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200

    assert set(response.json()) == {
        "instance_name",
        "instance_description",
        "registration_enabled",
        "server_version",
        "api_version",
    }


def test_instance_info_matches_public_schema(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200

    public_info = PublicInstanceInfoResponse.model_validate(
        response.json(),
    )

    assert public_info.instance_name == "BeenAround"
    assert public_info.instance_description is None
    assert public_info.registration_enabled is False
    assert public_info.server_version == get_application_version()
    assert public_info.api_version == "v1"


def test_instance_info_does_not_create_authentication_session(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert "Set-Cookie" not in response.headers
    assert not client.cookies


# ---------------------------------------------------------------------------
# Registration availability
# ---------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("setup_completed", "policy_enabled", "expected"),
    [
        (False, False, False),
        (False, True, False),
        (True, False, False),
        (True, True, True),
    ],
    ids=[
        "before-setup-registration-disabled",
        "before-setup-registration-enabled",
        "after-setup-registration-disabled",
        "after-setup-registration-enabled",
    ],
)
def test_instance_info_reports_effective_registration_policy(
    instance_client: tuple[TestClient, Engine, Settings],
    setup_completed: bool,
    policy_enabled: bool,
    expected: bool,
) -> None:
    client, engine, _ = instance_client

    configure_instance(
        engine,
        allow_public_registration=policy_enabled,
    )

    if setup_completed:
        create_existing_account(engine)

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert response.json()["registration_enabled"] is expected


@pytest.mark.parametrize(
    ("is_active", "is_admin"),
    [
        (True, False),
        (False, True),
        (False, False),
    ],
)
def test_instance_info_uses_existing_setup_completion_semantics(
    instance_client: tuple[TestClient, Engine, Settings],
    is_active: bool,
    is_admin: bool,
) -> None:
    client, engine, _ = instance_client

    configure_instance(
        engine,
        allow_public_registration=True,
    )

    create_existing_account(
        engine,
        is_active=is_active,
        is_admin=is_admin,
    )

    setup_status = client.get(SETUP_STATUS_URL)

    assert setup_status.status_code == 200
    assert setup_status.json()["setup_required"] is False

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert response.json()["registration_enabled"] is True


def test_instance_info_reflects_completed_setup(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    configure_instance(
        engine,
        allow_public_registration=True,
    )

    before = client.get(INSTANCE_URL)

    assert before.status_code == 200
    assert before.json()["registration_enabled"] is False

    complete_setup(client)

    after = client.get(INSTANCE_URL)

    assert after.status_code == 200
    assert after.json()["registration_enabled"] is True


def test_instance_info_keeps_registration_disabled_after_setup(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    complete_setup(client)

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert response.json()["registration_enabled"] is False


# ---------------------------------------------------------------------------
# Authentication independence
# ---------------------------------------------------------------------------


@pytest.mark.parametrize(
    "authorization",
    [
        "Bearer invalid-token",
        "Bearer",
        "Basic invalid-credentials",
        "invalid-authorization",
    ],
)
def test_instance_info_ignores_invalid_authorization_headers(
    instance_client: tuple[TestClient, Engine, Settings],
    authorization: str,
) -> None:
    client, _, _ = instance_client

    response = client.get(
        INSTANCE_URL,
        headers={"Authorization": authorization},
    )

    assert response.status_code == 200
    assert response.json()["instance_name"] == "BeenAround"


def test_instance_info_ignores_invalid_session_cookie(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    client.cookies.set(
        WEB_SESSION_COOKIE,
        "invalid-session-credential",
    )

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert response.json()["instance_name"] == "BeenAround"


def test_instance_info_does_not_expose_extra_fields_to_administrator(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    complete_setup(client)

    anonymous = client.get(INSTANCE_URL)

    assert anonymous.status_code == 200

    login_administrator(client)

    authenticated = client.get(INSTANCE_URL)

    assert authenticated.status_code == 200
    assert authenticated.json() == anonymous.json()


@pytest.mark.parametrize(
    "headers",
    [
        {},
        {"Origin": "https://untrusted.example"},
        {"Origin": "null"},
        {"Referer": "https://untrusted.example/login"},
    ],
)
def test_instance_info_does_not_require_trusted_origin(
    instance_client: tuple[TestClient, Engine, Settings],
    headers: dict[str, str],
) -> None:
    client, _, _ = instance_client

    client.cookies.set(
        WEB_SESSION_COOKIE,
        "invalid-session-credential",
    )

    response = client.get(
        INSTANCE_URL,
        headers=headers,
    )

    assert response.status_code == 200


# ---------------------------------------------------------------------------
# Persistence and administrative integration
# ---------------------------------------------------------------------------


def test_instance_info_reflects_administrative_updates(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    complete_setup(client)
    login_administrator(client)

    updated = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={
            "instance_name": "Our Adventures",
            "instance_description": "Exploring the world together.",
            "allow_public_registration": True,
        },
    )

    assert updated.status_code == 200, updated.text

    client.cookies.clear()

    public = client.get(INSTANCE_URL)

    assert public.status_code == 200

    assert public.json() == {
        "instance_name": "Our Adventures",
        "instance_description": "Exploring the world together.",
        "registration_enabled": True,
        "server_version": get_application_version(),
        "api_version": "v1",
    }


def test_instance_info_reflects_registration_being_disabled(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    complete_setup(client)
    login_administrator(client)

    enabled = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"allow_public_registration": True},
    )

    assert enabled.status_code == 200

    public = client.get(INSTANCE_URL)

    assert public.status_code == 200
    assert public.json()["registration_enabled"] is True

    disabled = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"allow_public_registration": False},
    )

    assert disabled.status_code == 200

    client.cookies.clear()

    public = client.get(INSTANCE_URL)

    assert public.status_code == 200
    assert public.json()["registration_enabled"] is False


def test_instance_info_reflects_description_being_cleared(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    complete_setup(client)
    login_administrator(client)

    updated = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"instance_description": "Temporary description"},
    )

    assert updated.status_code == 200

    cleared = client.patch(
        ADMIN_SETTINGS_URL,
        headers=ORIGIN,
        json={"instance_description": None},
    )

    assert cleared.status_code == 200

    client.cookies.clear()

    response = client.get(INSTANCE_URL)

    assert response.status_code == 200
    assert response.json()["instance_description"] is None


def test_instance_info_does_not_modify_database(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    executed_statements: list[str] = []

    def record_statement(
        connection,
        cursor,
        statement,
        parameters,
        context,
        executemany,
    ) -> None:
        executed_statements.append(
            statement.lstrip().upper(),
        )

    event.listen(
        engine,
        "before_cursor_execute",
        record_statement,
    )

    try:
        for _ in range(3):
            response = client.get(INSTANCE_URL)

            assert response.status_code == 200

    finally:
        event.remove(
            engine,
            "before_cursor_execute",
            record_statement,
        )

    assert executed_statements

    assert not any(
        statement.startswith(
            (
                "INSERT",
                "UPDATE",
                "DELETE",
                "REPLACE",
            )
        )
        for statement in executed_statements
    )

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        assert settings.updated_at.replace(tzinfo=UTC) == ORIGINAL_TIMESTAMP


# ---------------------------------------------------------------------------
# Failure handling
# ---------------------------------------------------------------------------


def test_instance_info_missing_configuration_returns_503(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        session.delete(settings)
        session.commit()

    response = client.get(INSTANCE_URL)

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Instance information is temporarily unavailable.",
    }

    assert response.headers["Cache-Control"] == "no-store"

    with Session(engine) as session:
        assert session.get(InstanceSettings, 1) is None


def test_instance_info_missing_table_returns_503(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    InstanceSettings.__table__.drop(engine)

    response = client.get(INSTANCE_URL)

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Instance information is temporarily unavailable.",
    }

    assert response.headers["Cache-Control"] == "no-store"

    assert "SELECT" not in response.text
    assert "no such table" not in response.text


def test_instance_info_setup_lookup_failure_returns_503(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, engine, _ = instance_client

    configure_instance(
        engine,
        allow_public_registration=True,
    )

    def reject_user_lookup(
        connection,
        cursor,
        statement,
        parameters,
        context,
        executemany,
    ) -> None:
        if statement.lstrip().upper().startswith("SELECT") and "FROM USERS" in statement.upper():
            cursor.execute("SELECT * FROM missing_test_table")

    event.listen(
        engine,
        "before_cursor_execute",
        reject_user_lookup,
    )

    try:
        response = client.get(INSTANCE_URL)

    finally:
        event.remove(
            engine,
            "before_cursor_execute",
            reject_user_lookup,
        )

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Instance information is temporarily unavailable.",
    }

    assert response.headers["Cache-Control"] == "no-store"

    assert "missing_test_table" not in response.text


def test_instance_info_translates_service_failure(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    with patch(
        "app.api.instance.get_public_info",
        side_effect=InstanceSettingsUnavailableError(
            "Sensitive internal database details",
        ),
    ):
        response = client.get(INSTANCE_URL)

    assert response.status_code == 503

    assert response.json() == {
        "detail": "Instance information is temporarily unavailable.",
    }

    assert response.headers["Cache-Control"] == "no-store"

    assert "Sensitive internal database details" not in response.text


def test_instance_info_recovers_after_temporary_failure(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    with patch(
        "app.api.instance.get_public_info",
        side_effect=InstanceSettingsUnavailableError(
            "Temporary failure",
        ),
    ):
        failed = client.get(INSTANCE_URL)

    assert failed.status_code == 503

    recovered = client.get(INSTANCE_URL)

    assert recovered.status_code == 200
    assert recovered.json()["instance_name"] == "BeenAround"


# ---------------------------------------------------------------------------
# HTTP and OpenAPI contracts
# ---------------------------------------------------------------------------


@pytest.mark.parametrize(
    "method",
    ["POST", "PUT", "PATCH", "DELETE"],
)
def test_instance_info_rejects_unsupported_methods(
    instance_client: tuple[TestClient, Engine, Settings],
    method: str,
) -> None:
    client, _, _ = instance_client

    response = client.request(
        method,
        INSTANCE_URL,
        json={
            "instance_name": "Unauthorized change",
            "registration_enabled": True,
        },
    )

    assert response.status_code == 405

    persisted = client.get(INSTANCE_URL)

    assert persisted.status_code == 200
    assert persisted.json()["instance_name"] == "BeenAround"
    assert persisted.json()["registration_enabled"] is False


def test_instance_info_openapi_contract(
    instance_client: tuple[TestClient, Engine, Settings],
) -> None:
    client, _, _ = instance_client

    response = client.get("/openapi.json")

    assert response.status_code == 200

    document = response.json()

    operations = document["paths"][INSTANCE_URL]

    assert set(operations) == {"get"}

    operation = operations["get"]

    assert "Instance" in operation["tags"]
    assert not operation.get("security")
    assert not operation.get("parameters")
    assert "requestBody" not in operation

    assert {"200", "503"}.issubset(
        operation["responses"],
    )

    response_schema = operation["responses"]["200"]["content"]["application/json"]["schema"]

    assert response_schema["$ref"] == ("#/components/schemas/PublicInstanceInfoResponse")

    schema = document["components"]["schemas"]["PublicInstanceInfoResponse"]

    assert set(schema["properties"]) == {
        "instance_name",
        "instance_description",
        "registration_enabled",
        "server_version",
        "api_version",
    }

    assert set(schema["required"]) == {
        "instance_name",
        "instance_description",
        "registration_enabled",
        "server_version",
        "api_version",
    }
