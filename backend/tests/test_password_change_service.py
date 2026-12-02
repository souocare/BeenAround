"""Tests for authenticated password changes."""

from collections.abc import Generator
from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.security import hash_password, verify_password
from app.db.base import Base
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.schemas.account import PasswordChangeRequest
from app.services.account_security import InvalidCurrentPasswordError
from app.services.password_change import (
    InvalidPasswordChangeSessionError,
    PasswordReuseError,
    change_password,
)


OLD_PASSWORD = "original-password-123"
NEW_PASSWORD = "updated-password-456"


@pytest.fixture
def database_engine(tmp_path: Path) -> Generator[Engine, None, None]:
    engine = create_database_engine(f"sqlite:///{tmp_path / 'password_change.db'}")

    Base.metadata.create_all(engine)

    yield engine

    engine.dispose()


def create_user_with_sessions(
    session: Session,
) -> tuple[User, AuthSession, AuthSession, AuthSession]:
    """Create one user with three active authentication sessions."""

    user = User(
        username="goncalo",
        email="goncalo@example.com",
        display_name="Gonçalo",
        password_hash=hash_password(OLD_PASSWORD),
    )

    session.add(user)
    session.flush()

    expires_at = datetime.now(UTC) + timedelta(days=30)

    current_session = AuthSession(
        user_id=user.id,
        session_type=AuthSessionType.WEB,
        credential_hash="a" * 64,
        expires_at=expires_at,
    )

    other_web_session = AuthSession(
        user_id=user.id,
        session_type=AuthSessionType.WEB,
        credential_hash="b" * 64,
        expires_at=expires_at,
    )

    mobile_session = AuthSession(
        user_id=user.id,
        session_type=AuthSessionType.MOBILE,
        credential_hash="c" * 64,
        expires_at=expires_at,
    )

    session.add_all(
        [
            current_session,
            other_web_session,
            mobile_session,
        ]
    )

    session.commit()

    return (
        user,
        current_session,
        other_web_session,
        mobile_session,
    )


def password_change_request(
    *,
    current_password: str = OLD_PASSWORD,
    new_password: str = NEW_PASSWORD,
) -> PasswordChangeRequest:
    return PasswordChangeRequest(
        current_password=current_password,
        new_password=new_password,
    )


def test_password_change_updates_hash_and_revokes_other_sessions(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        (
            user,
            current_auth_session,
            other_web,
            other_mobile,
        ) = create_user_with_sessions(session)

        original_hash = user.password_hash

        change_password(
            session=session,
            user=user,
            auth_session=current_auth_session,
            data=password_change_request(),
        )

        assert user.password_hash != original_hash

        assert verify_password(
            NEW_PASSWORD,
            user.password_hash,
        )

        assert not verify_password(
            OLD_PASSWORD,
            user.password_hash,
        )

        session.refresh(current_auth_session)
        session.refresh(other_web)
        session.refresh(other_mobile)

        assert current_auth_session.revoked_at is None
        assert other_web.revoked_at is not None
        assert other_mobile.revoked_at is not None


def test_incorrect_current_password_is_rejected(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        (
            user,
            current_auth_session,
            other_web,
            other_mobile,
        ) = create_user_with_sessions(session)

        with pytest.raises(InvalidCurrentPasswordError):
            change_password(
                session=session,
                user=user,
                auth_session=current_auth_session,
                data=password_change_request(
                    current_password="incorrect-password-123",
                ),
            )

        session.refresh(user)
        session.refresh(other_web)
        session.refresh(other_mobile)

        assert verify_password(OLD_PASSWORD, user.password_hash)
        assert other_web.revoked_at is None
        assert other_mobile.revoked_at is None


def test_password_reuse_is_rejected(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        (
            user,
            current_auth_session,
            other_web,
            other_mobile,
        ) = create_user_with_sessions(session)

        with pytest.raises(PasswordReuseError):
            change_password(
                session=session,
                user=user,
                auth_session=current_auth_session,
                data=password_change_request(
                    new_password=OLD_PASSWORD,
                ),
            )

        session.refresh(user)
        session.refresh(other_web)
        session.refresh(other_mobile)

        assert verify_password(OLD_PASSWORD, user.password_hash)
        assert other_web.revoked_at is None
        assert other_mobile.revoked_at is None


def test_revoked_current_session_cannot_change_password(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        (
            user,
            current_auth_session,
            other_web,
            other_mobile,
        ) = create_user_with_sessions(session)

        current_auth_session.revoked_at = datetime.now(UTC)
        session.commit()

        with pytest.raises(InvalidPasswordChangeSessionError):
            change_password(
                session=session,
                user=user,
                auth_session=current_auth_session,
                data=password_change_request(),
            )

        session.refresh(user)
        session.refresh(other_web)
        session.refresh(other_mobile)

        assert verify_password(OLD_PASSWORD, user.password_hash)
        assert other_web.revoked_at is None
        assert other_mobile.revoked_at is None


def test_expired_current_session_cannot_change_password(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        (
            user,
            current_auth_session,
            other_web,
            other_mobile,
        ) = create_user_with_sessions(session)

        current_auth_session.expires_at = datetime.now(UTC) - timedelta(minutes=1)

        session.commit()

        with pytest.raises(InvalidPasswordChangeSessionError):
            change_password(
                session=session,
                user=user,
                auth_session=current_auth_session,
                data=password_change_request(),
            )

        session.refresh(user)
        session.refresh(other_web)
        session.refresh(other_mobile)

        assert verify_password(OLD_PASSWORD, user.password_hash)
        assert other_web.revoked_at is None
        assert other_mobile.revoked_at is None
