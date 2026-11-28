from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select, update
from sqlalchemy.orm import Session
from sqlalchemy.sql.elements import ColumnElement

from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User


def _active_session_conditions(
    now: datetime,
) -> tuple[ColumnElement[bool], ...]:
    """Return the SQL predicates shared by active session queries."""

    return (
        AuthSession.revoked_at.is_(None),
        AuthSession.expires_at > now,
    )


class AuthSessionRepository:
    """Persistence operations for authentication sessions."""

    def __init__(self, session: Session) -> None:
        self._session = session

    def add(self, auth_session: AuthSession) -> None:
        self._session.add(auth_session)

    def get_by_id(self, session_id: UUID) -> AuthSession | None:
        return self._session.get(AuthSession, session_id)

    def get_by_credential_hash(
        self,
        credential_hash: str,
    ) -> AuthSession | None:
        return self._session.scalar(
            select(AuthSession).where(AuthSession.credential_hash == credential_hash)
        )

    def list_by_user(self, user_id: UUID) -> list[AuthSession]:
        return list(
            self._session.scalars(select(AuthSession).where(AuthSession.user_id == user_id))
        )

    def rotate_mobile_credential(
        self,
        *,
        session_id: UUID,
        old_credential_hash: str,
        new_credential_hash: str,
        now: datetime,
    ) -> bool:
        """Atomically replace a valid Mobile refresh credential."""

        statement = (
            update(AuthSession)
            .where(
                AuthSession.id == session_id,
                AuthSession.session_type == AuthSessionType.MOBILE,
                AuthSession.credential_hash == old_credential_hash,
                *_active_session_conditions(now),
            )
            .values(
                credential_hash=new_credential_hash,
                last_used_at=now,
            )
            .execution_options(synchronize_session=False)
        )

        result = self._session.execute(statement)

        return result.rowcount == 1

    def revoke_mobile_by_credential_hash(
        self,
        *,
        credential_hash: str,
        now: datetime,
    ) -> bool:
        """Atomically revoke a Mobile session using its current credential."""

        statement = (
            update(AuthSession)
            .where(
                AuthSession.credential_hash == credential_hash,
                AuthSession.session_type == AuthSessionType.MOBILE,
                *_active_session_conditions(now),
            )
            .values(
                revoked_at=now,
            )
            .execution_options(synchronize_session=False)
        )

        result = self._session.execute(statement)

        return result.rowcount == 1

    def revoke_other_sessions(
        self,
        *,
        user_id: UUID,
        exclude_session_id: UUID,
        now: datetime,
    ) -> int:
        """Revoke all other active sessions without committing.

        The caller owns the transaction.
        """

        statement = (
            update(AuthSession)
            .where(
                AuthSession.user_id == user_id,
                AuthSession.id != exclude_session_id,
                AuthSession.revoked_at.is_(None),
            )
            .values(revoked_at=now)
            .execution_options(synchronize_session=False)
        )

        result = self._session.execute(statement)

        return result.rowcount

    def revoke_all_sessions(
        self,
        *,
        user_id: UUID,
        now: datetime,
    ) -> int:
        """Revoke every non-revoked session belonging to a user.

        Includes both Web and Mobile sessions.

        The caller owns the transaction.
        """

        statement = (
            update(AuthSession)
            .where(
                AuthSession.user_id == user_id,
                AuthSession.revoked_at.is_(None),
            )
            .values(revoked_at=now)
            .execution_options(synchronize_session=False)
        )

        result = self._session.execute(statement)

        return result.rowcount

    def list_active_by_user(
        self,
        *,
        user_id: UUID,
        now: datetime,
    ) -> list[AuthSession]:
        """List non-revoked, non-expired sessions for one user."""

        statement = (
            select(AuthSession)
            .where(
                AuthSession.user_id == user_id,
                *_active_session_conditions(now),
            )
            .order_by(
                AuthSession.created_at.desc(),
                AuthSession.id.desc(),
            )
        )

        return list(self._session.scalars(statement))

    def count_active_sessions(
        self,
        *,
        now: datetime,
    ) -> int:
        """Count valid authentication sessions belonging to active accounts."""

        statement = (
            select(func.count(AuthSession.id))
            .select_from(AuthSession)
            .join(User, User.id == AuthSession.user_id)
            .where(
                *_active_session_conditions(now),
                User.is_active.is_(True),
            )
        )

        return self._session.execute(statement).scalar_one()

    def revoke_active_for_user(
        self,
        *,
        session_id: UUID,
        user_id: UUID,
        exclude_session_id: UUID,
        now: datetime,
    ) -> bool:
        """Atomically revoke an active session owned by the user.

        The current session is explicitly excluded.

        The caller owns the transaction.
        """

        statement = (
            update(AuthSession)
            .where(
                AuthSession.id == session_id,
                AuthSession.user_id == user_id,
                AuthSession.id != exclude_session_id,
                *_active_session_conditions(now),
            )
            .values(revoked_at=now)
            .execution_options(synchronize_session=False)
        )

        result = self._session.execute(statement)

        return result.rowcount == 1

    def ensure_active_for_management(
        self,
        *,
        session_id: UUID,
        user_id: UUID,
        now: datetime,
    ) -> bool:
        """Validate the acting session under SQLite's write reservation.

        The conditional UPDATE acquires the transaction's write
        reservation without changing session business data or timestamps.

        The caller must keep the transaction open until its session
        management operation completes.
        """

        statement = (
            update(AuthSession)
            .where(
                AuthSession.id == session_id,
                AuthSession.user_id == user_id,
                *_active_session_conditions(now),
            )
            .values(
                expires_at=AuthSession.expires_at,
                updated_at=AuthSession.updated_at,
            )
            .execution_options(synchronize_session=False)
        )

        result = self._session.execute(statement)

        return result.rowcount == 1
