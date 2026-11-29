"""Application service tests for public account registration."""

from collections.abc import Generator
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch
from uuid import UUID

import pytest
from sqlalchemy import func, select, text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.orm import Session

from app.core.security import verify_password
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.schemas.registration import (
    RegistrationRequest,
    RegistrationResponse,
)
from app.services.registration import (
    RegistrationIdentityConflictError,
    RegistrationServiceUnavailableError,
    RegistrationUnavailableError,
    register_user,
)


TEST_PASSWORD = "strong-test-password-123"

ORIGINAL_TIMESTAMP = datetime(
    2020,
    1,
    1,
    12,
    0,
    tzinfo=UTC,
)


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Provide an isolated file-backed SQLite database."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'registration_service.db'}"
    )

    User.__table__.create(engine)
    AuthSession.__table__.create(engine)
    InstanceSettings.__table__.create(engine)

    try:
        yield engine

    finally:
        engine.dispose()


def seed_instance(
    engine: Engine,
    *,
    setup_completed: bool = True,
    registration_enabled: bool = True,
    include_settings: bool = True,
) -> None:
    """Initialize the instance for a registration scenario."""

    with Session(engine) as session:
        if setup_completed:
            session.add(
                User(
                    username="administrator",
                    email="admin@example.com",
                    display_name="Administrator",
                    password_hash="existing-password-hash",
                    is_active=True,
                    is_admin=True,
                )
            )

        if include_settings:
            session.add(
                InstanceSettings(
                    id=1,
                    instance_name="BeenAround",
                    allow_public_registration=registration_enabled,
                    created_at=ORIGINAL_TIMESTAMP,
                    updated_at=ORIGINAL_TIMESTAMP,
                )
            )

        session.commit()


@pytest.fixture
def registration_engine(
    database_engine: Engine,
) -> Engine:
    """Provide an initialized instance allowing public registration."""

    seed_instance(database_engine)

    return database_engine


def registration_request(
    **changes: object,
) -> RegistrationRequest:
    """Build a validated registration request."""

    payload = {
        "username": "traveluser",
        "email": "traveler@example.com",
        "display_name": "Travel User",
        "password": TEST_PASSWORD,
    }

    payload.update(changes)

    return RegistrationRequest.model_validate(payload)


def register_account(
    engine: Engine,
    **changes: object,
) -> RegistrationResponse:
    """Register an account using a production-style request session."""

    with Session(
        engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        return register_user(
            session=session,
            data=registration_request(**changes),
        )


def count_users(engine: Engine) -> int:
    with Session(engine) as session:
        return session.scalar(
            select(func.count()).select_from(User)
        ) or 0


def count_auth_sessions(engine: Engine) -> int:
    with Session(engine) as session:
        return session.scalar(
            select(func.count()).select_from(AuthSession)
        ) or 0


def test_registration_creates_persistent_account(
    registration_engine: Engine,
) -> None:
    response = register_account(registration_engine)

    assert isinstance(response, RegistrationResponse)
    assert isinstance(response.id, UUID)

    assert response.username == "traveluser"
    assert response.display_name == "Travel User"

    with Session(registration_engine) as session:
        user = session.get(User, response.id)

        assert user is not None
        assert user.username == "traveluser"
        assert user.email == "traveler@example.com"
        assert user.display_name == "Travel User"

        assert user.created_at is not None
        assert user.updated_at is not None

    assert count_users(registration_engine) == 2


def test_registration_creates_active_non_administrator(
    registration_engine: Engine,
) -> None:
    response = register_account(registration_engine)

    with Session(registration_engine) as session:
        user = session.get(User, response.id)

        assert user is not None
        assert user.is_active is True
        assert user.is_admin is False


def test_registration_hashes_password(
    registration_engine: Engine,
) -> None:
    response = register_account(registration_engine)

    with Session(registration_engine) as session:
        user = session.get(User, response.id)

        assert user is not None

        assert user.password_hash != TEST_PASSWORD
        assert user.password_hash.startswith("$argon2id$")

        assert verify_password(
            TEST_PASSWORD,
            user.password_hash,
        )

        assert not verify_password(
            "incorrect-password",
            user.password_hash,
        )


def test_registration_normalizes_identity(
    registration_engine: Engine,
) -> None:
    response = register_account(
        registration_engine,
        username=" TravelUser ",
        email=" TRAVELER@EXAMPLE.COM ",
        display_name=" Travel User ",
    )

    assert response.username == "traveluser"
    assert response.display_name == "Travel User"

    with Session(registration_engine) as session:
        user = session.get(User, response.id)

        assert user is not None
        assert user.email == "traveler@example.com"


@pytest.mark.parametrize(
    ("email", "display_name"),
    [
        (None, None),
        ("", ""),
        ("   ", "   "),
        (None, "Travel User"),
        ("traveler@example.com", None),
    ],
)
def test_registration_supports_optional_fields(
    registration_engine: Engine,
    email: str | None,
    display_name: str | None,
) -> None:
    response = register_account(
        registration_engine,
        email=email,
        display_name=display_name,
    )

    expected_email = email.strip() if email else None
    expected_display_name = (
        display_name.strip() if display_name else None
    )

    with Session(registration_engine) as session:
        user = session.get(User, response.id)

        assert user is not None
        assert user.email == (expected_email or None)

        assert user.display_name == (
            expected_display_name or None
        )


def test_registration_accepts_minimal_request(
    registration_engine: Engine,
) -> None:
    data = RegistrationRequest(
        username="minimal_user",
        password=TEST_PASSWORD,
    )

    with Session(registration_engine) as session:
        response = register_user(
            session=session,
            data=data,
        )

    assert response.username == "minimal_user"
    assert response.display_name is None

    with Session(registration_engine) as session:
        user = session.get(User, response.id)

        assert user is not None
        assert user.email is None
        assert user.display_name is None


def test_registration_does_not_create_authentication_session(
    registration_engine: Engine,
) -> None:
    register_account(registration_engine)

    assert count_auth_sessions(registration_engine) == 0


def test_registration_response_excludes_private_fields(
    registration_engine: Engine,
) -> None:
    response = register_account(registration_engine)

    assert response.model_dump(mode="json") == {
        "id": str(response.id),
        "username": "traveluser",
        "display_name": "Travel User",
    }

    serialized = response.model_dump_json()

    assert TEST_PASSWORD not in serialized
    assert "traveler@example.com" not in serialized
    assert "password_hash" not in serialized
    assert "is_admin" not in serialized
    assert "is_active" not in serialized


@pytest.mark.parametrize(
    ("setup_completed", "registration_enabled"),
    [
        (False, False),
        (False, True),
        (True, False),
    ],
    ids=[
        "setup-incomplete-policy-disabled",
        "setup-incomplete-policy-enabled",
        "setup-completed-policy-disabled",
    ],
)
def test_registration_rejects_unavailable_policy(
    database_engine: Engine,
    setup_completed: bool,
    registration_enabled: bool,
) -> None:
    seed_instance(
        database_engine,
        setup_completed=setup_completed,
        registration_enabled=registration_enabled,
    )

    original_count = count_users(database_engine)

    with Session(database_engine) as session:
        with pytest.raises(
            RegistrationUnavailableError,
            match="Public registration is not available.",
        ):
            register_user(
                session=session,
                data=registration_request(),
            )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(database_engine) == original_count
    assert count_auth_sessions(database_engine) == 0


@pytest.mark.parametrize(
    "setup_completed",
    [True, False],
)
def test_registration_fails_closed_when_settings_are_missing(
    database_engine: Engine,
    setup_completed: bool,
) -> None:
    seed_instance(
        database_engine,
        setup_completed=setup_completed,
        include_settings=False,
    )

    original_count = count_users(database_engine)

    with Session(database_engine) as session:
        with pytest.raises(
            RegistrationServiceUnavailableError,
            match="Public registration is temporarily unavailable.",
        ):
            register_user(
                session=session,
                data=registration_request(),
            )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(database_engine) == original_count

    with Session(database_engine) as session:
        assert session.get(InstanceSettings, 1) is None


def test_registration_fails_closed_when_settings_table_is_missing(
    registration_engine: Engine,
) -> None:
    InstanceSettings.__table__.drop(registration_engine)

    with Session(registration_engine) as session:
        with pytest.raises(
            RegistrationServiceUnavailableError
        ) as captured:
            register_user(
                session=session,
                data=registration_request(),
            )

        assert isinstance(
            captured.value.__cause__,
            OperationalError,
        )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(registration_engine) == 1


@pytest.mark.parametrize(
    ("username", "email"),
    [
        ("administrator", "new@example.com"),
        ("new_user", "admin@example.com"),
        (" ADMINISTRATOR ", "new@example.com"),
        ("new_user", " ADMIN@EXAMPLE.COM "),
        ("administrator", "admin@example.com"),
    ],
    ids=[
        "duplicate-username",
        "duplicate-email",
        "normalized-duplicate-username",
        "normalized-duplicate-email",
        "duplicate-username-and-email",
    ],
)
def test_registration_rejects_existing_identity(
    registration_engine: Engine,
    username: str,
    email: str,
) -> None:
    with Session(registration_engine) as session:
        with pytest.raises(
            RegistrationIdentityConflictError,
            match="Username or email already exists.",
        ):
            register_user(
                session=session,
                data=registration_request(
                    username=username,
                    email=email,
                ),
            )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(registration_engine) == 1
    assert count_auth_sessions(registration_engine) == 0


@pytest.mark.parametrize(
    ("username", "email"),
    [
        ("inactive_user", "new@example.com"),
        ("new_user", "inactive@example.com"),
    ],
)
def test_registration_cannot_reuse_inactive_account_identity(
    registration_engine: Engine,
    username: str,
    email: str,
) -> None:
    with Session(registration_engine) as session:
        session.add(
            User(
                username="inactive_user",
                email="inactive@example.com",
                password_hash="existing-password-hash",
                is_active=False,
                is_admin=False,
            )
        )

        session.commit()

    with pytest.raises(RegistrationIdentityConflictError):
        register_account(
            registration_engine,
            username=username,
            email=email,
        )

    assert count_users(registration_engine) == 2


def test_registration_allows_multiple_accounts_without_email(
    registration_engine: Engine,
) -> None:
    first = register_account(
        registration_engine,
        username="first_user",
        email=None,
    )

    second = register_account(
        registration_engine,
        username="second_user",
        email=None,
    )

    assert first.id != second.id
    assert count_users(registration_engine) == 3


def test_disabled_registration_does_not_hash_password(
    database_engine: Engine,
) -> None:
    seed_instance(
        database_engine,
        registration_enabled=False,
    )

    with patch(
        "app.services.user_creation.hash_password"
    ) as mocked_hash:
        with pytest.raises(RegistrationUnavailableError):
            register_account(database_engine)

    mocked_hash.assert_not_called()

    assert count_users(database_engine) == 1


def test_duplicate_registration_does_not_hash_password(
    registration_engine: Engine,
) -> None:
    with patch(
        "app.services.user_creation.hash_password"
    ) as mocked_hash:
        with pytest.raises(RegistrationIdentityConflictError):
            register_account(
                registration_engine,
                username="administrator",
            )

    mocked_hash.assert_not_called()

    assert count_users(registration_engine) == 1


def test_registration_preserves_instance_settings(
    registration_engine: Engine,
) -> None:
    def read_settings() -> tuple:
        with Session(registration_engine) as session:
            settings = session.get(InstanceSettings, 1)

            assert settings is not None

            return (
                settings.instance_name,
                settings.instance_description,
                settings.allow_public_registration,
                settings.created_at,
                settings.updated_at,
            )

    original = read_settings()

    register_account(registration_engine)

    assert read_settings() == original


def test_registration_preserves_existing_administrator(
    registration_engine: Engine,
) -> None:
    def read_administrator() -> tuple:
        with Session(registration_engine) as session:
            administrator = session.scalar(
                select(User).where(
                    User.username == "administrator"
                )
            )

            assert administrator is not None

            return (
                administrator.id,
                administrator.username,
                administrator.email,
                administrator.password_hash,
                administrator.is_active,
                administrator.is_admin,
                administrator.created_at,
                administrator.updated_at,
            )

    original = read_administrator()

    register_account(registration_engine)

    assert read_administrator() == original


@pytest.mark.parametrize(
    ("username", "email"),
    [
        ("administrator", "new@example.com"),
        ("new_user", "admin@example.com"),
    ],
)
def test_registration_translates_database_identity_conflict(
    registration_engine: Engine,
    username: str,
    email: str,
) -> None:
    with Session(registration_engine) as session:
        with patch(
            "app.services.user_creation.get_user_by_login",
            return_value=None,
        ):
            with pytest.raises(
                RegistrationIdentityConflictError
            ):
                register_user(
                    session=session,
                    data=registration_request(
                        username=username,
                        email=email,
                    ),
                )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(registration_engine) == 1


def test_unrelated_integrity_failure_is_not_identity_conflict(
    registration_engine: Engine,
) -> None:
    with registration_engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_registration
                BEFORE INSERT ON users
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'Registration rejected by test'
                    );
                END
                """
            )
        )

    with Session(registration_engine) as session:
        with pytest.raises(
            RegistrationServiceUnavailableError
        ) as captured:
            register_user(
                session=session,
                data=registration_request(),
            )

        assert isinstance(
            captured.value.__cause__,
            IntegrityError,
        )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(registration_engine) == 1

    with registration_engine.begin() as connection:
        connection.execute(
            text("DROP TRIGGER reject_registration")
        )

    response = register_account(registration_engine)

    assert response.username == "traveluser"
    assert count_users(registration_engine) == 2


def test_registration_rolls_back_after_hashing_failure(
    registration_engine: Engine,
) -> None:
    with Session(registration_engine) as session:
        with patch(
            "app.services.user_creation.hash_password",
            side_effect=RuntimeError("Hashing failed"),
        ):
            with pytest.raises(
                RuntimeError,
                match="Hashing failed",
            ):
                register_user(
                    session=session,
                    data=registration_request(),
                )

        assert session.is_active is True
        assert not session.in_transaction()

        assert count_users(registration_engine) == 1

        response = register_user(
            session=session,
            data=registration_request(),
        )

    assert response.username == "traveluser"
    assert count_users(registration_engine) == 2


def test_registration_rolls_back_after_response_build_failure(
    registration_engine: Engine,
) -> None:
    with Session(registration_engine) as session:
        with patch(
            "app.services.registration.RegistrationResponse.model_validate",
            side_effect=RuntimeError("Response construction failed"),
        ):
            with pytest.raises(
                RuntimeError,
                match="Response construction failed",
            ):
                register_user(
                    session=session,
                    data=registration_request(),
                )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(registration_engine) == 1


def test_registration_rolls_back_after_commit_failure(
    registration_engine: Engine,
) -> None:
    with Session(
        registration_engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:

        def fail_commit() -> None:
            user = session.scalar(
                select(User).where(
                    User.username == "traveluser"
                )
            )

            assert user is not None
            assert count_users(registration_engine) == 1

            raise OperationalError(
                "COMMIT",
                None,
                RuntimeError("Simulated commit failure"),
            )

        with patch.object(
            session,
            "commit",
            side_effect=fail_commit,
        ):
            with pytest.raises(
                RegistrationServiceUnavailableError
            ):
                register_user(
                    session=session,
                    data=registration_request(),
                )

        assert session.is_active is True
        assert not session.in_transaction()

        assert count_users(registration_engine) == 1

        response = register_account(registration_engine)

    assert response.username == "traveluser"
    assert count_users(registration_engine) == 2


def test_registration_rolls_back_after_write_reservation_failure(
    registration_engine: Engine,
) -> None:
    with Session(registration_engine) as session:
        with patch.object(
            session,
            "execute",
            side_effect=OperationalError(
                "BEGIN IMMEDIATE",
                None,
                RuntimeError("Database is locked"),
            ),
        ):
            with pytest.raises(
                RegistrationServiceUnavailableError
            ):
                register_user(
                    session=session,
                    data=registration_request(),
                )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(registration_engine) == 1


def test_registration_session_can_be_reused_after_conflict(
    registration_engine: Engine,
) -> None:
    with Session(
        registration_engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        with pytest.raises(
            RegistrationIdentityConflictError
        ):
            register_user(
                session=session,
                data=registration_request(
                    username="administrator",
                ),
            )

        assert not session.in_transaction()

        response = register_user(
            session=session,
            data=registration_request(),
        )

        assert not session.in_transaction()

    assert response.username == "traveluser"
    assert count_users(registration_engine) == 2


@pytest.mark.parametrize(
    "expire_on_commit",
    [True, False],
)
def test_registration_returns_independent_response_snapshot(
    registration_engine: Engine,
    expire_on_commit: bool,
) -> None:
    with Session(
        registration_engine,
        autoflush=False,
        expire_on_commit=expire_on_commit,
    ) as session:
        response = register_user(
            session=session,
            data=registration_request(),
        )

        assert not session.in_transaction()

    # The response remains usable after the ORM session is closed.
    assert isinstance(response.id, UUID)
    assert response.username == "traveluser"
    assert response.display_name == "Travel User"

    assert response.model_dump(mode="json") == {
        "id": str(response.id),
        "username": "traveluser",
        "display_name": "Travel User",
    }


def test_registration_reloads_previously_loaded_instance_settings(
    registration_engine: Engine,
) -> None:
    with Session(
        registration_engine,
        autoflush=False,
        expire_on_commit=False,
    ) as stale_session:
        stale_settings = stale_session.get(
            InstanceSettings,
            1,
        )

        assert stale_settings is not None
        assert stale_settings.allow_public_registration is True

        # Finish the read transaction while preserving the cached ORM
        # entity, as expire_on_commit is disabled.
        stale_session.commit()

        with Session(registration_engine) as writer:
            settings = writer.get(InstanceSettings, 1)

            assert settings is not None

            settings.allow_public_registration = False

            writer.commit()

        assert stale_settings.allow_public_registration is True

        with pytest.raises(RegistrationUnavailableError):
            register_user(
                session=stale_session,
                data=registration_request(),
            )

        assert not stale_session.in_transaction()

    assert count_users(registration_engine) == 1


@pytest.mark.parametrize(
    ("is_active", "is_admin"),
    [
        (False, True),
        (True, False),
        (False, False),
    ],
)
def test_registration_uses_existing_setup_completion_semantics(
    database_engine: Engine,
    is_active: bool,
    is_admin: bool,
) -> None:
    """Setup completion is based on whether any account exists."""

    seed_instance(
        database_engine,
        setup_completed=False,
        registration_enabled=True,
    )

    with Session(database_engine) as session:
        session.add(
            User(
                username="existing_user",
                password_hash="existing-password-hash",
                is_active=is_active,
                is_admin=is_admin,
            )
        )

        session.commit()

    response = register_account(database_engine)

    assert response.username == "traveluser"
    assert count_users(database_engine) == 2