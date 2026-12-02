"""Tests for instance settings application services."""

from datetime import UTC, datetime, timedelta
from pathlib import Path
from unittest.mock import patch
from uuid import uuid4

import pytest
from sqlalchemy import func, select
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.core.version import get_application_version
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.schemas.instance_settings import InstanceSettingsUpdateRequest
from app.services.admin_authorization import (
    InvalidActingAdministratorError,
    InvalidActingAdministratorSessionError,
)
from app.services.instance_settings import (
    InstanceSettingsUnavailableError,
    get_public_info,
    get_settings,
    update_settings,
)

ORIGINAL_TIMESTAMP = datetime(
    2020,
    1,
    1,
    12,
    0,
    tzinfo=UTC,
)


@pytest.fixture
def engine(tmp_path: Path):
    """Provide an isolated database for instance settings services."""

    database_engine = create_database_engine(
        f"sqlite:///{tmp_path / 'instance_settings_service.db'}"
    )

    User.__table__.create(database_engine)
    AuthSession.__table__.create(database_engine)
    InstanceSettings.__table__.create(database_engine)

    try:
        yield database_engine

    finally:
        database_engine.dispose()


@pytest.fixture
def seeded_engine(engine):
    """Provide a database containing the default instance configuration."""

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

    return engine


@pytest.fixture
def administrator_environment(seeded_engine):
    """Provide an active administrator and authentication session."""

    with Session(seeded_engine) as session:
        administrator = User(
            username="administrator",
            password_hash="test-hash",
            is_active=True,
            is_admin=True,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        session.add(administrator)
        session.flush()

        auth_session = AuthSession(
            user_id=administrator.id,
            session_type=AuthSessionType.WEB,
            credential_hash="a" * 64,
            expires_at=datetime.now(UTC) + timedelta(days=1),
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        session.add(auth_session)
        session.flush()

        administrator_id = administrator.id
        auth_session_id = auth_session.id

        session.commit()

    return seeded_engine, administrator_id, auth_session_id


def apply_patch(environment, **changes):
    """Execute an administrative update using an isolated session."""

    engine, administrator_id, auth_session_id = environment

    with Session(
        engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        return update_settings(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            data=InstanceSettingsUpdateRequest(**changes),
        )


def read_settings(engine):
    """Read settings through a new database session."""

    with Session(engine) as session:
        return get_settings(session=session)


def read_public_info(engine):
    """Read public instance information through a new session."""

    with Session(engine) as session:
        return get_public_info(session=session)


def test_get_settings_returns_default_configuration(
    seeded_engine,
) -> None:
    response = read_settings(seeded_engine)

    assert response.instance_name == "BeenAround"
    assert response.instance_description is None
    assert response.allow_public_registration is False
    assert response.created_at == ORIGINAL_TIMESTAMP
    assert response.updated_at == ORIGINAL_TIMESTAMP


def test_get_settings_returns_timezone_aware_timestamps(
    seeded_engine,
) -> None:
    response = read_settings(seeded_engine)

    assert response.created_at.utcoffset() == timedelta(0)
    assert response.updated_at.utcoffset() == timedelta(0)


def test_get_settings_does_not_modify_configuration(
    seeded_engine,
) -> None:
    original = read_settings(seeded_engine)

    for _ in range(3):
        assert read_settings(seeded_engine) == original


def test_get_settings_rejects_missing_configuration(
    engine,
) -> None:
    with pytest.raises(InstanceSettingsUnavailableError):
        read_settings(engine)

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(InstanceSettings))

        assert count == 0


def test_update_instance_name(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    response = apply_patch(
        administrator_environment,
        instance_name="Family Adventures",
    )

    assert response.instance_name == "Family Adventures"
    assert response.instance_description is None
    assert response.allow_public_registration is False

    assert read_settings(engine) == response


def test_update_instance_description(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    response = apply_patch(
        administrator_environment,
        instance_description="Our travel journal.",
    )

    assert response.instance_name == "BeenAround"
    assert response.instance_description == "Our travel journal."

    assert read_settings(engine) == response


def test_enable_public_registration(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    response = apply_patch(
        administrator_environment,
        allow_public_registration=True,
    )

    assert response.allow_public_registration is True
    assert read_settings(engine) == response


def test_disable_public_registration(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    apply_patch(
        administrator_environment,
        allow_public_registration=True,
    )

    response = apply_patch(
        administrator_environment,
        allow_public_registration=False,
    )

    assert response.allow_public_registration is False
    assert read_settings(engine) == response


def test_update_all_settings(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    response = apply_patch(
        administrator_environment,
        instance_name="Family Adventures",
        instance_description="Our travel history.",
        allow_public_registration=True,
    )

    assert response.instance_name == "Family Adventures"
    assert response.instance_description == "Our travel history."
    assert response.allow_public_registration is True

    assert read_settings(engine) == response


def test_update_preserves_omitted_fields(
    administrator_environment,
) -> None:
    apply_patch(
        administrator_environment,
        instance_description="Existing description",
        allow_public_registration=True,
    )

    response = apply_patch(
        administrator_environment,
        instance_name="Updated name",
    )

    assert response.instance_name == "Updated name"
    assert response.instance_description == "Existing description"
    assert response.allow_public_registration is True


def test_explicit_null_clears_description(
    administrator_environment,
) -> None:
    apply_patch(
        administrator_environment,
        instance_description="Existing description",
    )

    response = apply_patch(
        administrator_environment,
        instance_description=None,
    )

    assert response.instance_description is None


def test_blank_description_clears_description(
    administrator_environment,
) -> None:
    apply_patch(
        administrator_environment,
        instance_description="Existing description",
    )

    response = apply_patch(
        administrator_environment,
        instance_description="   ",
    )

    assert response.instance_description is None


def test_update_preserves_creation_timestamp(
    administrator_environment,
) -> None:
    response = apply_patch(
        administrator_environment,
        instance_name="Updated name",
    )

    assert response.created_at == ORIGINAL_TIMESTAMP


def test_effective_update_changes_modification_timestamp(
    administrator_environment,
) -> None:
    response = apply_patch(
        administrator_environment,
        instance_name="Updated name",
    )

    assert response.updated_at > ORIGINAL_TIMESTAMP


def test_empty_patch_preserves_configuration(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    original = read_settings(engine)

    response = apply_patch(administrator_environment)

    assert response == original
    assert read_settings(engine) == original


@pytest.mark.parametrize(
    "changes",
    [
        {"instance_name": "BeenAround"},
        {"instance_name": "  BeenAround  "},
        {"instance_description": None},
        {"instance_description": "   "},
        {"allow_public_registration": False},
        {
            "instance_name": "BeenAround",
            "instance_description": None,
            "allow_public_registration": False,
        },
    ],
)
def test_idempotent_patch_preserves_timestamps(
    administrator_environment,
    changes,
) -> None:
    engine, _, _ = administrator_environment

    original = read_settings(engine)

    response = apply_patch(
        administrator_environment,
        **changes,
    )

    assert response == original
    assert read_settings(engine) == original


def test_update_preserves_administrator_and_session_timestamps(
    administrator_environment,
) -> None:
    engine, administrator_id, auth_session_id = administrator_environment

    apply_patch(
        administrator_environment,
        instance_name="Updated name",
    )

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)
        auth_session = session.get(AuthSession, auth_session_id)

        assert administrator is not None
        assert auth_session is not None

        assert administrator.updated_at == ORIGINAL_TIMESTAMP.replace(tzinfo=None)

        assert auth_session.updated_at == ORIGINAL_TIMESTAMP.replace(tzinfo=None)


def test_update_rejects_missing_configuration(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        session.delete(settings)
        session.commit()

    with pytest.raises(InstanceSettingsUnavailableError):
        apply_patch(
            administrator_environment,
            instance_name="Must not recreate",
        )

    with Session(engine) as session:
        assert session.get(InstanceSettings, 1) is None


@pytest.mark.parametrize(
    "changes",
    [
        {"is_admin": False},
        {"is_active": False},
    ],
)
def test_update_rejects_invalid_administrator(
    administrator_environment,
    changes,
) -> None:
    engine, administrator_id, _ = administrator_environment

    original = read_settings(engine)

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)

        assert administrator is not None

        for field, value in changes.items():
            setattr(administrator, field, value)

        session.commit()

    with pytest.raises(InvalidActingAdministratorError):
        apply_patch(
            administrator_environment,
            instance_name="Unauthorized change",
        )

    assert read_settings(engine) == original


@pytest.mark.parametrize(
    "changes",
    [
        {"revoked_at": ORIGINAL_TIMESTAMP},
        {"expires_at": ORIGINAL_TIMESTAMP},
    ],
)
def test_update_rejects_invalid_authentication_session(
    administrator_environment,
    changes,
) -> None:
    engine, _, auth_session_id = administrator_environment

    original = read_settings(engine)

    with Session(engine) as session:
        auth_session = session.get(AuthSession, auth_session_id)

        assert auth_session is not None

        for field, value in changes.items():
            setattr(auth_session, field, value)

        session.commit()

    with pytest.raises(InvalidActingAdministratorSessionError):
        apply_patch(
            administrator_environment,
            instance_name="Unauthorized change",
        )

    assert read_settings(engine) == original


def test_empty_patch_still_requires_valid_administrator(
    administrator_environment,
) -> None:
    engine, administrator_id, _ = administrator_environment

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)

        assert administrator is not None

        administrator.is_admin = False
        session.commit()

    with pytest.raises(InvalidActingAdministratorError):
        apply_patch(administrator_environment)


def test_idempotent_patch_still_requires_valid_session(
    administrator_environment,
) -> None:
    engine, _, auth_session_id = administrator_environment

    with Session(engine) as session:
        auth_session = session.get(AuthSession, auth_session_id)

        assert auth_session is not None

        auth_session.revoked_at = datetime.now(UTC)
        session.commit()

    with pytest.raises(InvalidActingAdministratorSessionError):
        apply_patch(
            administrator_environment,
            instance_name="BeenAround",
        )


def test_unknown_session_cannot_update_settings(
    administrator_environment,
) -> None:
    engine, administrator_id, _ = administrator_environment

    original = read_settings(engine)

    with Session(engine) as session, pytest.raises(InvalidActingAdministratorSessionError):
        update_settings(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=uuid4(),
            data=InstanceSettingsUpdateRequest(
                instance_name="Unauthorized change",
            ),
        )

    assert read_settings(engine) == original


@pytest.mark.parametrize(
    ("setup_completed", "registration_allowed", "expected"),
    [
        (False, False, False),
        (False, True, False),
        (True, False, False),
        (True, True, True),
    ],
)
def test_effective_public_registration_policy(
    seeded_engine,
    setup_completed,
    registration_allowed,
    expected,
) -> None:
    with Session(seeded_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.allow_public_registration = registration_allowed

        if setup_completed:
            session.add(
                User(
                    username="administrator",
                    password_hash="test-hash",
                    is_active=True,
                    is_admin=True,
                )
            )

        session.commit()

    response = read_public_info(seeded_engine)

    assert response.registration_enabled is expected


def test_public_info_returns_customized_identity(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    apply_patch(
        administrator_environment,
        instance_name="Family Adventures",
        instance_description="Our travel journal.",
        allow_public_registration=True,
    )

    response = read_public_info(engine)

    assert response.model_dump() == {
        "instance_name": "Family Adventures",
        "instance_description": "Our travel journal.",
        "registration_enabled": True,
        "server_version": get_application_version(),
        "api_version": "v1",
    }


def test_public_info_reflects_registration_policy_changes(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    assert read_public_info(engine).registration_enabled is False

    apply_patch(
        administrator_environment,
        allow_public_registration=True,
    )

    assert read_public_info(engine).registration_enabled is True

    apply_patch(
        administrator_environment,
        allow_public_registration=False,
    )

    assert read_public_info(engine).registration_enabled is False


def test_public_info_does_not_modify_configuration(
    seeded_engine,
) -> None:
    original = read_settings(seeded_engine)

    for _ in range(3):
        read_public_info(seeded_engine)

    assert read_settings(seeded_engine) == original


def test_public_info_rejects_missing_configuration(
    engine,
) -> None:
    with pytest.raises(InstanceSettingsUnavailableError):
        read_public_info(engine)

    with Session(engine) as session:
        count = session.scalar(select(func.count()).select_from(InstanceSettings))

        assert count == 0


def test_get_settings_translates_database_errors(
    seeded_engine,
) -> None:
    with (
        patch(
            "app.services.instance_settings.InstanceSettingsRepository.get_settings",
            side_effect=OperationalError(
                "SELECT",
                {},
                Exception("Database unavailable"),
            ),
        ),
        pytest.raises(InstanceSettingsUnavailableError),
    ):
        read_settings(seeded_engine)


def test_public_info_translates_database_errors(
    seeded_engine,
) -> None:
    with (
        patch(
            "app.services.instance_settings.InstanceSettingsRepository.get_settings",
            side_effect=OperationalError(
                "SELECT",
                {},
                Exception("Database unavailable"),
            ),
        ),
        pytest.raises(InstanceSettingsUnavailableError),
    ):
        read_public_info(seeded_engine)


def test_public_info_translates_setup_query_errors(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    apply_patch(
        administrator_environment,
        allow_public_registration=True,
    )

    with (
        patch(
            "app.services.registration_policy.any_users_exist",
            side_effect=OperationalError(
                "SELECT",
                {},
                Exception("Database unavailable"),
            ),
        ),
        pytest.raises(InstanceSettingsUnavailableError),
    ):
        read_public_info(engine)


def test_update_rolls_back_on_database_error(
    administrator_environment,
) -> None:
    engine, administrator_id, auth_session_id = administrator_environment

    original = read_settings(engine)

    with Session(engine) as session:
        with (
            patch.object(
                session,
                "commit",
                side_effect=OperationalError(
                    "COMMIT",
                    {},
                    Exception("Database unavailable"),
                ),
            ),
            pytest.raises(InstanceSettingsUnavailableError),
        ):
            update_settings(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                data=InstanceSettingsUpdateRequest(
                    instance_name="Must be rolled back",
                    allow_public_registration=True,
                ),
            )

        assert not session.in_transaction()

    assert read_settings(engine) == original


def test_update_rolls_back_on_unexpected_error(
    administrator_environment,
) -> None:
    engine, administrator_id, auth_session_id = administrator_environment

    original = read_settings(engine)

    with Session(engine) as session:
        with (
            patch.object(
                session,
                "commit",
                side_effect=RuntimeError("Unexpected failure"),
            ),
            pytest.raises(
                RuntimeError,
                match="Unexpected failure",
            ),
        ):
            update_settings(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                data=InstanceSettingsUpdateRequest(
                    instance_name="Must be rolled back",
                ),
            )

        assert not session.in_transaction()

    assert read_settings(engine) == original


def test_update_returns_persisted_snapshot(
    administrator_environment,
) -> None:
    engine, _, _ = administrator_environment

    first = apply_patch(
        administrator_environment,
        instance_name="First name",
    )

    second = apply_patch(
        administrator_environment,
        instance_name="Second name",
    )

    assert first.instance_name == "First name"
    assert second.instance_name == "Second name"
    assert read_settings(engine) == second
