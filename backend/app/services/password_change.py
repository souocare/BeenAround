"""Secure password changes for authenticated accounts."""

from datetime import UTC, datetime

from sqlalchemy import update
from sqlalchemy.orm import Session

from app.core.security import hash_password, verify_password
from app.models.auth_session import AuthSession
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository
from app.schemas.account import PasswordChangeRequest
from app.services.auth_sessions import normalize_datetime


class InvalidCurrentPasswordError(Exception):
    """The supplied current password is invalid or outdated."""


class PasswordReuseError(Exception):
    """The new password matches the current password."""


class InvalidPasswordChangeSessionError(Exception):
    """The authenticated session is no longer valid."""


def change_password(
    *,
    session: Session,
    user: User,
    auth_session: AuthSession,
    data: PasswordChangeRequest,
) -> None:
    """Change a password and revoke other sessions atomically.

    The current authenticated session remains valid.

    A conditional database update prevents concurrent password
    changes from silently overwriting one another.

    The transaction is committed on success and rolled back on failure.
    """

    current_password = data.current_password.get_secret_value()
    new_password = data.new_password.get_secret_value()

    now = datetime.now(UTC)

    try:
        if auth_session.user_id != user.id:
            raise InvalidPasswordChangeSessionError("Authentication session is invalid.")

        original_password_hash = user.password_hash

        if not verify_password(
            current_password,
            original_password_hash,
        ):
            raise InvalidCurrentPasswordError("Current password is incorrect.")

        if verify_password(
            new_password,
            original_password_hash,
        ):
            raise PasswordReuseError("New password must differ from the current password.")

        new_password_hash = hash_password(new_password)

        # This conditional UPDATE acquires SQLite's write reservation.
        #
        # If another request changed the password after this request
        # loaded the user, the old hash will no longer match.
        result = session.execute(
            update(User)
            .where(
                User.id == user.id,
                User.password_hash == original_password_hash,
                User.is_active.is_(True),
            )
            .values(password_hash=new_password_hash)
            .execution_options(synchronize_session=False)
        )

        if result.rowcount != 1:
            raise InvalidCurrentPasswordError("Current password is incorrect.")

        # Re-read the authentication session after acquiring the write
        # reservation. This prevents a concurrent session revocation
        # from being overlooked.
        session.refresh(auth_session)

        if (
            auth_session.user_id != user.id
            or auth_session.revoked_at is not None
            or normalize_datetime(auth_session.expires_at) <= now
        ):
            raise InvalidPasswordChangeSessionError("Authentication session is invalid.")

        repository = AuthSessionRepository(session)

        repository.revoke_other_sessions(
            user_id=user.id,
            exclude_session_id=auth_session.id,
            now=now,
        )

        # The password update and session revocations are persisted
        # together, or neither operation is persisted.
        session.commit()

    except Exception:
        session.rollback()
        raise

    session.refresh(user)
