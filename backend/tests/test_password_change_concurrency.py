"""Concurrency and transaction safety tests for password changes."""

from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from pathlib import Path
from threading import Event
from uuid import UUID

import pytest
from sqlalchemy import text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from app.core.security import hash_password, verify_password
from app.core.session_credentials import generate_session_credential
from app.db.base import Base
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository
from app.schemas.account import PasswordChangeRequest
from app.services.auth_sessions import (
    AuthSessionService,
    InvalidRefreshTokenError,
)
from app.services.account_security import InvalidCurrentPasswordError
from app.services.password_change import (
    InvalidPasswordChangeSessionError,
    change_password,
)


OLD_PASSWORD = "original-password-123"
NEW_PASSWORD = "updated-password-456"
COMPETING_PASSWORD = "competing-password-789"


@pytest.fixture
def database_engine(tmp_path: Path) -> Generator[Engine, None, None]:
    """Provide independent connections to a file-backed SQLite database."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'password_change_concurrency.db'}")

    Base.metadata.create_all(engine)

    yield engine

    engine.dispose()


@pytest.fixture
def account_ids(
    database_engine: Engine,
) -> tuple[UUID, UUID, UUID, UUID, str]:
    """Create two users and three sessions for the first account."""

    mobile_credential = generate_session_credential()
    expires_at = datetime.now(UTC) + timedelta(days=30)

    with Session(database_engine) as session:
        user = User(
            username="goncalo",
            email="goncalo@example.com",
            display_name="Gonçalo",
            password_hash=hash_password(OLD_PASSWORD),
        )

        other_user = User(
            username="anotheruser",
            email="another@example.com",
            display_name="Another User",
            password_hash=hash_password(OLD_PASSWORD),
        )

        session.add_all([user, other_user])
        session.flush()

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
            credential_hash=mobile_credential.hash,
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
            user.id,
            other_user.id,
            current_session.id,
            mobile_session.id,
            mobile_credential.value,
        )


def password_request(
    new_password: str = NEW_PASSWORD,
) -> PasswordChangeRequest:
    return PasswordChangeRequest(
        current_password=OLD_PASSWORD,
        new_password=new_password,
    )


def test_stale_concurrent_password_change_is_rejected(
    database_engine: Engine,
    account_ids: tuple[UUID, UUID, UUID, UUID, str],
) -> None:
    """A request using an outdated password hash must not overwrite it."""

    user_id, _, current_session_id, _, _ = account_ids

    worker_ready = Event()
    release_worker = Event()

    def competing_change() -> None:
        with Session(database_engine) as session:
            user = session.get(User, user_id)
            auth_session = session.get(
                AuthSession,
                current_session_id,
            )

            assert user is not None
            assert auth_session is not None

            # The competing request has already loaded the old hash.
            original_hash = user.password_hash

            worker_ready.set()

            if not release_worker.wait(timeout=15):
                raise TimeoutError("Competing request was not released.")

            assert user.password_hash == original_hash

            change_password(
                session=session,
                user=user,
                auth_session=auth_session,
                data=password_request(COMPETING_PASSWORD),
            )

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(competing_change)

        try:
            assert worker_ready.wait(timeout=15)

            # Commit the first password change while the competing
            # request still holds its previously loaded User object.
            with Session(database_engine) as session:
                user = session.get(User, user_id)
                auth_session = session.get(
                    AuthSession,
                    current_session_id,
                )

                assert user is not None
                assert auth_session is not None

                change_password(
                    session=session,
                    user=user,
                    auth_session=auth_session,
                    data=password_request(),
                )

            release_worker.set()

            with pytest.raises(InvalidCurrentPasswordError):
                future.result(timeout=15)

        finally:
            release_worker.set()

    with Session(database_engine) as session:
        user = session.get(User, user_id)

        assert user is not None

        assert verify_password(
            NEW_PASSWORD,
            user.password_hash,
        )

        assert not verify_password(
            COMPETING_PASSWORD,
            user.password_hash,
        )


def test_stale_mobile_refresh_cannot_restore_revoked_session(
    database_engine: Engine,
    account_ids: tuple[UUID, UUID, UUID, UUID, str],
) -> None:
    """A refresh request cannot reactivate a session revoked meanwhile."""

    user_id, _, current_session_id, mobile_session_id, credential = account_ids

    worker_ready = Event()
    release_worker = Event()

    def competing_refresh() -> None:
        with Session(database_engine) as session:
            service = AuthSessionService(
                session=session,
                repository=AuthSessionRepository(session),
                idle_expire_days=30,
            )

            # Simulate a request that resolved the session before
            # another device changed the account password.
            resolved = service.resolve(credential)

            assert resolved is not None

            worker_ready.set()

            if not release_worker.wait(timeout=15):
                raise TimeoutError("Refresh request was not released.")

            service.rotate_mobile_credential(credential)

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(competing_refresh)

        try:
            assert worker_ready.wait(timeout=15)

            with Session(database_engine) as session:
                user = session.get(User, user_id)
                current = session.get(
                    AuthSession,
                    current_session_id,
                )

                assert user is not None
                assert current is not None

                change_password(
                    session=session,
                    user=user,
                    auth_session=current,
                    data=password_request(),
                )

            release_worker.set()

            with pytest.raises(InvalidRefreshTokenError):
                future.result(timeout=15)

        finally:
            release_worker.set()

    with Session(database_engine) as session:
        mobile_session = session.get(
            AuthSession,
            mobile_session_id,
        )

        assert mobile_session is not None
        assert mobile_session.revoked_at is not None


def test_revocation_failure_rolls_back_password_change(
    database_engine: Engine,
    account_ids: tuple[UUID, UUID, UUID, UUID, str],
) -> None:
    """Password changes and session revocations share one transaction."""

    user_id, _, current_session_id, mobile_session_id, _ = account_ids

    # This test-only trigger forces session revocation to fail.
    # The password UPDATE must be rolled back as well.
    with database_engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_password_session_revocation
                BEFORE UPDATE OF revoked_at ON auth_sessions
                WHEN NEW.revoked_at IS NOT NULL
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'Session revocation rejected by test'
                    );
                END
                """
            )
        )

    try:
        with Session(database_engine) as session:
            user = session.get(User, user_id)
            current = session.get(
                AuthSession,
                current_session_id,
            )

            assert user is not None
            assert current is not None

            with pytest.raises(IntegrityError):
                change_password(
                    session=session,
                    user=user,
                    auth_session=current,
                    data=password_request(),
                )

        # Verify persisted state using a fresh session.
        with Session(database_engine) as session:
            user = session.get(User, user_id)
            mobile = session.get(
                AuthSession,
                mobile_session_id,
            )

            assert user is not None
            assert mobile is not None

            assert verify_password(
                OLD_PASSWORD,
                user.password_hash,
            )

            assert mobile.revoked_at is None

    finally:
        with database_engine.begin() as connection:
            connection.execute(text("DROP TRIGGER IF EXISTS reject_password_session_revocation"))


def test_other_users_session_cannot_change_password(
    database_engine: Engine,
    account_ids: tuple[UUID, UUID, UUID, UUID, str],
) -> None:
    """The authentication session must belong to the target account."""

    user_id, other_user_id, current_session_id, _, _ = account_ids

    with Session(database_engine) as session:
        other_user = session.get(User, other_user_id)

        foreign_session = session.get(
            AuthSession,
            current_session_id,
        )

        assert other_user is not None
        assert foreign_session is not None

        with pytest.raises(InvalidPasswordChangeSessionError):
            change_password(
                session=session,
                user=other_user,
                auth_session=foreign_session,
                data=password_request(),
            )

    with Session(database_engine) as session:
        first_user = session.get(User, user_id)
        second_user = session.get(User, other_user_id)

        assert first_user is not None
        assert second_user is not None

        assert verify_password(
            OLD_PASSWORD,
            first_user.password_hash,
        )

        assert verify_password(
            OLD_PASSWORD,
            second_user.password_hash,
        )
