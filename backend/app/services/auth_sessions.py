from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import UUID

from sqlalchemy.orm import Session

from app.core.session_credentials import (
    generate_session_credential,
    hash_session_credential,
)
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository


@dataclass(frozen=True, slots=True)
class CreatedAuthSession:
    session: AuthSession
    credential: str


class InvalidRefreshTokenError(ValueError):
    """Raised when a Mobile refresh credential cannot be used."""


class CurrentSessionRevocationError(ValueError):
    """Raised when attempting to revoke the current session."""


class InvalidSessionManagementError(ValueError):
    """The session authorizing a management operation is no longer valid."""


def normalize_datetime(value: datetime) -> datetime:
    """Normalize SQLite and timezone-aware datetimes to UTC."""
    if value.tzinfo is None:
        return value.replace(tzinfo=UTC)

    return value.astimezone(UTC)


class AuthSessionService:
    """Manage persistent authentication sessions."""

    def __init__(
        self,
        *,
        session: Session,
        repository: AuthSessionRepository,
        idle_expire_days: int,
    ) -> None:
        if idle_expire_days <= 0:
            raise ValueError("Session expiration must be positive.")

        self._session = session
        self._repository = repository
        self._idle_expiration = timedelta(days=idle_expire_days)

    def create(
        self,
        *,
        user_id: UUID,
        session_type: AuthSessionType,
        now: datetime | None = None,
    ) -> CreatedAuthSession:
        current_time = normalize_datetime(now or datetime.now(UTC))
        credential = generate_session_credential()

        auth_session = AuthSession(
            user_id=user_id,
            session_type=session_type,
            credential_hash=credential.hash,
            expires_at=current_time + self._idle_expiration,
            last_used_at=current_time,
        )

        self._repository.add(auth_session)
        self._session.commit()
        self._session.refresh(auth_session)

        return CreatedAuthSession(
            session=auth_session,
            credential=credential.value,
        )

    def resolve(
        self,
        credential: str,
        *,
        now: datetime | None = None,
    ) -> AuthSession | None:
        if not credential:
            return None

        auth_session = self._repository.get_by_credential_hash(hash_session_credential(credential))

        if auth_session is None:
            return None

        current_time = normalize_datetime(now or datetime.now(UTC))

        if auth_session.revoked_at is not None:
            return None

        if normalize_datetime(auth_session.expires_at) <= current_time:
            return None

        return auth_session

    def revoke(
        self,
        *,
        session_id: UUID,
        now: datetime | None = None,
    ) -> bool:
        auth_session = self._repository.get_by_id(session_id)

        if auth_session is None:
            return False

        if auth_session.revoked_at is None:
            auth_session.revoked_at = normalize_datetime(now or datetime.now(UTC))
            self._session.commit()

        return True

    def revoke_for_user(
        self,
        *,
        session_id: UUID,
        user_id: UUID,
        now: datetime | None = None,
    ) -> bool:
        auth_session = self._repository.get_by_id(session_id)

        if auth_session is None or auth_session.user_id != user_id:
            return False

        return self.revoke(session_id=session_id, now=now)

    def rotate_mobile_credential(
        self,
        credential: str,
        *,
        now: datetime | None = None,
    ) -> CreatedAuthSession:
        """Atomically rotate a valid Mobile refresh credential."""

        if not credential:
            raise InvalidRefreshTokenError("Invalid refresh token.")

        current_time = normalize_datetime(now or datetime.now(UTC))

        auth_session = self.resolve(credential, now=current_time)

        if auth_session is None or auth_session.session_type != AuthSessionType.MOBILE:
            raise InvalidRefreshTokenError("Invalid refresh token.")

        user = self._session.get(User, auth_session.user_id)

        if user is None or not user.is_active:
            raise InvalidRefreshTokenError("Invalid refresh token.")

        new_credential = generate_session_credential()

        try:
            rotated = self._repository.rotate_mobile_credential(
                session_id=auth_session.id,
                old_credential_hash=hash_session_credential(credential),
                new_credential_hash=new_credential.hash,
                now=current_time,
            )

            if not rotated:
                self._session.rollback()
                raise InvalidRefreshTokenError("Invalid refresh token.")

            self._session.commit()

        except Exception:
            self._session.rollback()
            raise

        self._session.refresh(auth_session)

        return CreatedAuthSession(
            session=auth_session,
            credential=new_credential.value,
        )

    def revoke_mobile_credential(
        self,
        credential: str,
        *,
        now: datetime | None = None,
    ) -> None:
        """Revoke a Mobile session without revealing credential validity."""

        if not credential:
            return

        current_time = normalize_datetime(now or datetime.now(UTC))

        try:
            self._repository.revoke_mobile_by_credential_hash(
                credential_hash=hash_session_credential(credential),
                now=current_time,
            )
            self._session.commit()
        except Exception:
            self._session.rollback()
            raise

    def list_active_sessions(
        self,
        *,
        user_id: UUID,
        current_session_id: UUID,
        now: datetime | None = None,
    ) -> list[AuthSession]:
        """List the current user's active sessions, current first."""

        current_time = normalize_datetime(now or datetime.now(UTC))

        sessions = self._repository.list_active_by_user(
            user_id=user_id,
            now=current_time,
        )

        return sorted(
            sessions,
            key=lambda item: (
                item.id != current_session_id,
                -normalize_datetime(item.created_at).timestamp(),
                str(item.id),
            ),
        )

    def revoke_other_session(
        self,
        *,
        user_id: UUID,
        current_session_id: UUID,
        target_session_id: UUID,
        now: datetime | None = None,
    ) -> bool:
        """Atomically revoke another session using a valid acting session."""

        if target_session_id == current_session_id:
            raise CurrentSessionRevocationError("The current session cannot be revoked here.")

        current_time = normalize_datetime(now or datetime.now(UTC))

        try:
            acting_session_valid = self._repository.ensure_active_for_management(
                session_id=current_session_id,
                user_id=user_id,
                now=current_time,
            )

            if not acting_session_valid:
                raise InvalidSessionManagementError("Authentication session is no longer valid.")

            revoked = self._repository.revoke_active_for_user(
                session_id=target_session_id,
                user_id=user_id,
                exclude_session_id=current_session_id,
                now=current_time,
            )

            self._session.commit()

            return revoked

        except Exception:
            self._session.rollback()
            raise

    def revoke_all_other_sessions(
        self,
        *,
        user_id: UUID,
        current_session_id: UUID,
        now: datetime | None = None,
    ) -> int:
        """Atomically revoke other sessions using a valid acting session."""

        current_time = normalize_datetime(now or datetime.now(UTC))

        try:
            acting_session_valid = self._repository.ensure_active_for_management(
                session_id=current_session_id,
                user_id=user_id,
                now=current_time,
            )

            if not acting_session_valid:
                raise InvalidSessionManagementError("Authentication session is no longer valid.")

            revoked_count = self._repository.revoke_other_sessions(
                user_id=user_id,
                exclude_session_id=current_session_id,
                now=current_time,
            )

            self._session.commit()

            return revoked_count

        except Exception:
            self._session.rollback()
            raise
