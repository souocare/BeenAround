"""Concurrency tests for permanent account deletion."""

from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from pathlib import Path
from threading import Barrier
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.db.base import Base
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.repositories.users import count_active_administrators
from app.schemas.account import AccountDeletionRequest
from app.services.account_deletion import delete_account
from app.services.administrator_policy import LastActiveAdministratorError


TEST_PASSWORD = "correct-password-123"


def test_concurrent_account_deletions_preserve_active_administrator(
    tmp_path: Path,
) -> None:
    """Two administrators cannot concurrently delete the final admin."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'account_deletion.db'}")

    Base.metadata.create_all(engine)

    try:
        accounts: list[tuple[UUID, UUID]] = []

        password_hash = hash_password(TEST_PASSWORD)
        expires_at = datetime.now(UTC) + timedelta(days=30)

        with Session(engine) as session:
            for index in range(2):
                user = User(
                    username=f"admin_{index}",
                    password_hash=password_hash,
                    is_active=True,
                    is_admin=True,
                )

                session.add(user)
                session.flush()

                auth_session = AuthSession(
                    user_id=user.id,
                    session_type=AuthSessionType.WEB,
                    credential_hash=str(index) * 64,
                    expires_at=expires_at,
                )

                session.add(auth_session)
                session.flush()

                accounts.append((user.id, auth_session.id))

            session.commit()

        barrier = Barrier(2)

        def attempt_deletion(
            user_id: UUID,
            session_id: UUID,
        ) -> str:
            with Session(engine) as session:
                user = session.get(User, user_id)
                auth_session = session.get(AuthSession, session_id)

                assert user is not None
                assert auth_session is not None

                barrier.wait(timeout=10)

                try:
                    delete_account(
                        session=session,
                        user=user,
                        auth_session=auth_session,
                        data=AccountDeletionRequest(
                            current_password=TEST_PASSWORD,
                        ),
                    )

                except LastActiveAdministratorError:
                    return "blocked"

                return "deleted"

        with ThreadPoolExecutor(max_workers=2) as executor:
            futures = [
                executor.submit(
                    attempt_deletion,
                    user_id,
                    session_id,
                )
                for user_id, session_id in accounts
            ]

            results = [future.result(timeout=30) for future in futures]

        assert sorted(results) == ["blocked", "deleted"]

        with Session(engine) as session:
            assert count_active_administrators(session) == 1

            remaining_users = list(session.scalars(select(User)))

            remaining_sessions = list(session.scalars(select(AuthSession)))

            assert len(remaining_users) == 1
            assert len(remaining_sessions) == 1

            assert remaining_sessions[0].user_id == remaining_users[0].id

    finally:
        engine.dispose()
