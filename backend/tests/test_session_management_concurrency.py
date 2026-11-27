"""Concurrency tests for authenticated session management."""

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

from app.models.auth_session import AuthSession

import pytest
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository
from app.services.auth_sessions import (
    AuthSessionService,
    InvalidSessionManagementError,
)


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    engine = create_database_engine(f"sqlite:///{tmp_path / 'session_management_concurrency.db'}")

    Base.metadata.create_all(engine)

    yield engine

    engine.dispose()


@pytest.fixture
def session_ids(
    database_engine: Engine,
) -> tuple[UUID, UUID, UUID]:
    """Create one user with an acting session and two other sessions."""

    with Session(database_engine) as session:
        user = User(
            username="session-management-user",
            password_hash="test-password-hash",
        )

        session.add(user)
        session.flush()

        expires_at = datetime.now(UTC) + timedelta(days=30)

        acting_session = AuthSession(
            user_id=user.id,
            session_type=AuthSessionType.WEB,
            credential_hash="a" * 64,
            expires_at=expires_at,
        )

        other_session = AuthSession(
            user_id=user.id,
            session_type=AuthSessionType.MOBILE,
            credential_hash="b" * 64,
            expires_at=expires_at,
        )

        session.add_all([acting_session, other_session])
        session.commit()

        return (
            user.id,
            acting_session.id,
            other_session.id,
        )


def make_service(session: Session) -> AuthSessionService:
    return AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )


@pytest.mark.parametrize(
    "operation",
    [
        "revoke_one",
        "revoke_others",
    ],
)
def test_revoked_acting_session_cannot_manage_other_sessions(
    database_engine: Engine,
    session_ids: tuple[UUID, UUID, UUID],
    operation: str,
) -> None:
    """A stale request cannot manage sessions after losing authorization."""

    user_id, acting_session_id, other_session_id = session_ids

    worker_ready = Event()
    release_worker = Event()

    def stale_management_request() -> None:
        with Session(database_engine) as session:
            service = make_service(session)

            # Simulate the authentication dependency having already
            # resolved the acting session.
            acting_session = session.get(
                AuthSession,
                acting_session_id,
            )

            assert acting_session is not None
            assert acting_session.revoked_at is None

            worker_ready.set()

            if not release_worker.wait(timeout=15):
                raise TimeoutError("Session management request was not released.")

            # The request continues with an ORM object that was loaded
            # before the acting session was revoked.
            if operation == "revoke_one":
                service.revoke_other_session(
                    user_id=user_id,
                    current_session_id=acting_session_id,
                    target_session_id=other_session_id,
                )

            else:
                service.revoke_all_other_sessions(
                    user_id=user_id,
                    current_session_id=acting_session_id,
                )

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(stale_management_request)

        try:
            assert worker_ready.wait(timeout=15)

            # Another request revokes the acting session and commits
            # before the stale management request resumes.
            with Session(database_engine) as session:
                service = make_service(session)

                assert service.revoke_for_user(
                    session_id=acting_session_id,
                    user_id=user_id,
                )

            release_worker.set()

            with pytest.raises(InvalidSessionManagementError):
                future.result(timeout=15)

        finally:
            release_worker.set()

    # Verify the persisted state using a new database session.
    with Session(database_engine) as session:
        acting = session.get(AuthSession, acting_session_id)
        other = session.get(AuthSession, other_session_id)

        assert acting is not None
        assert other is not None

        assert acting.revoked_at is not None

        # The stale request must not have revoked this session.
        assert other.revoked_at is None

def test_session_revocation_failure_rolls_back(
    database_engine: Engine,
    session_ids: tuple[UUID, UUID, UUID],
) -> None:
    """A database failure must not leave a partial session revocation."""

    user_id, acting_session_id, other_session_id = session_ids

    with database_engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_session_management_revocation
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
            service = make_service(session)

            with pytest.raises(IntegrityError):
                service.revoke_other_session(
                    user_id=user_id,
                    current_session_id=acting_session_id,
                    target_session_id=other_session_id,
                )

        with Session(database_engine) as session:
            acting = session.get(AuthSession, acting_session_id)
            other = session.get(AuthSession, other_session_id)

            assert acting is not None
            assert other is not None

            assert acting.revoked_at is None
            assert other.revoked_at is None

    finally:
        with database_engine.begin() as connection:
            connection.execute(
                text(
                    "DROP TRIGGER IF EXISTS "
                    "reject_session_management_revocation"
                )
            )