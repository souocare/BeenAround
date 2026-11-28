"""Tests for shared transactional administrator authorization."""

from datetime import UTC, datetime, timedelta
from pathlib import Path
from uuid import uuid4

import pytest
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.services.admin_authorization import (
    InvalidActingAdministratorError,
    InvalidActingAdministratorSessionError,
    authorize_admin_mutation,
)


NOW = datetime(2026, 11, 28, 12, 0, tzinfo=UTC)
ORIGINAL_TIMESTAMP = NOW - timedelta(days=1)


@pytest.fixture
def authorization_environment(tmp_path: Path):
    """Provide an isolated database with an administrator and a session."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'admin_authorization.db'}"
    )

    Base.metadata.create_all(engine)

    try:
        with Session(engine) as session:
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
                expires_at=NOW + timedelta(days=1),
                created_at=ORIGINAL_TIMESTAMP,
                updated_at=ORIGINAL_TIMESTAMP,
            )

            session.add(auth_session)
            session.flush()

            administrator_id = administrator.id
            auth_session_id = auth_session.id

            session.commit()

        yield engine, administrator_id, auth_session_id

    finally:
        engine.dispose()


def test_valid_administrator_can_authorize_mutation(
    authorization_environment,
) -> None:
    engine, administrator_id, auth_session_id = authorization_environment

    with Session(engine) as session:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=NOW,
        )

        assert session.in_transaction()

        session.commit()


def test_authorization_preserves_user_and_session_timestamps(
    authorization_environment,
) -> None:
    engine, administrator_id, auth_session_id = authorization_environment

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)
        auth_session = session.get(AuthSession, auth_session_id)

        assert administrator is not None
        assert auth_session is not None

        original_user_created_at = administrator.created_at
        original_user_updated_at = administrator.updated_at

        original_session_created_at = auth_session.created_at
        original_session_updated_at = auth_session.updated_at
        original_session_expires_at = auth_session.expires_at
        original_session_last_used_at = auth_session.last_used_at

        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=NOW,
        )

        session.commit()

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)
        auth_session = session.get(AuthSession, auth_session_id)

        assert administrator is not None
        assert auth_session is not None

        assert administrator.created_at == original_user_created_at
        assert administrator.updated_at == original_user_updated_at

        assert auth_session.created_at == original_session_created_at
        assert auth_session.updated_at == original_session_updated_at
        assert auth_session.expires_at == original_session_expires_at
        assert auth_session.last_used_at == original_session_last_used_at


@pytest.mark.parametrize(
    "changes",
    [
        {"is_admin": False},
        {"is_active": False},
        {"is_admin": False, "is_active": False},
    ],
)
def test_invalid_administrator_is_rejected(
    authorization_environment,
    changes,
) -> None:
    engine, administrator_id, auth_session_id = authorization_environment

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)

        assert administrator is not None

        for field, value in changes.items():
            setattr(administrator, field, value)

        session.commit()

    with Session(engine) as session:
        with pytest.raises(InvalidActingAdministratorError):
            authorize_admin_mutation(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                now=NOW,
            )

        session.rollback()


@pytest.mark.parametrize(
    "changes",
    [
        {"revoked_at": NOW - timedelta(minutes=1)},
        {"expires_at": NOW},
        {"expires_at": NOW - timedelta(seconds=1)},
    ],
)
def test_invalid_authentication_session_is_rejected(
    authorization_environment,
    changes,
) -> None:
    engine, administrator_id, auth_session_id = authorization_environment

    with Session(engine) as session:
        auth_session = session.get(AuthSession, auth_session_id)

        assert auth_session is not None

        for field, value in changes.items():
            setattr(auth_session, field, value)

        session.commit()

    with Session(engine) as session:
        with pytest.raises(InvalidActingAdministratorSessionError):
            authorize_admin_mutation(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                now=NOW,
            )

        session.rollback()


def test_unknown_authentication_session_is_rejected(
    authorization_environment,
) -> None:
    engine, administrator_id, _ = authorization_environment

    with Session(engine) as session:
        with pytest.raises(InvalidActingAdministratorSessionError):
            authorize_admin_mutation(
                session=session,
                administrator_id=administrator_id,
                auth_session_id=uuid4(),
                now=NOW,
            )

        session.rollback()


def test_session_cannot_authorize_another_administrator(
    authorization_environment,
) -> None:
    engine, _, auth_session_id = authorization_environment

    with Session(engine) as session:
        other_administrator = User(
            username="other_administrator",
            password_hash="test-hash",
            is_active=True,
            is_admin=True,
        )

        session.add(other_administrator)
        session.flush()

        other_administrator_id = other_administrator.id

        session.commit()

    with Session(engine) as session:
        with pytest.raises(InvalidActingAdministratorSessionError):
            authorize_admin_mutation(
                session=session,
                administrator_id=other_administrator_id,
                auth_session_id=auth_session_id,
                now=NOW,
            )

        session.rollback()


def test_authorization_does_not_commit_caller_transaction(
    authorization_environment,
) -> None:
    engine, administrator_id, auth_session_id = authorization_environment

    with Session(engine) as session:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=NOW,
        )

        administrator = session.get(User, administrator_id)

        assert administrator is not None

        administrator.display_name = "Uncommitted change"

        session.flush()
        session.rollback()

    with Session(engine) as session:
        administrator = session.get(User, administrator_id)

        assert administrator is not None
        assert administrator.display_name is None


def test_authorization_revalidates_stale_administrator(
    authorization_environment,
) -> None:
    engine, administrator_id, auth_session_id = authorization_environment

    with Session(engine) as stale_session:
        administrator = stale_session.get(User, administrator_id)

        assert administrator is not None
        assert administrator.is_admin is True

        with Session(engine) as other_session:
            current_administrator = other_session.get(
                User,
                administrator_id,
            )

            assert current_administrator is not None

            current_administrator.is_admin = False
            other_session.commit()

        assert administrator.is_admin is True

        with pytest.raises(InvalidActingAdministratorError):
            authorize_admin_mutation(
                session=stale_session,
                administrator_id=administrator_id,
                auth_session_id=auth_session_id,
                now=NOW,
            )

        stale_session.rollback()