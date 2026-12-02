"""Secure and transactional deletion of authenticated accounts."""

from datetime import UTC, datetime

from sqlalchemy.orm import Session

from app.core.security import verify_password
from app.models.auth_session import AuthSession
from app.models.user import User
from app.repositories.account_deletion import (
    ensure_account_deletion_integrity,
)
from app.repositories.auth_sessions import AuthSessionRepository
from app.schemas.account import AccountDeletionRequest
from app.services.account_security import InvalidCurrentPasswordError
from app.services.administrator_policy import (
    ensure_administrator_can_be_removed,
)
from app.services.auth_sessions import normalize_datetime


class InvalidAccountDeletionSessionError(Exception):
    """The account or authentication session is no longer valid."""


def delete_account(
    *,
    session: Session,
    user: User,
    auth_session: AuthSession,
    data: AccountDeletionRequest,
) -> None:
    """Permanently delete an authenticated account and its owned data.

    Security guarantees:

    - The account is determined exclusively by authentication.
    - The current password must be verified.
    - Password verification occurs before acquiring the write reservation.
    - The authentication session is revalidated within the write transaction.
    - Account activation and password state are revalidated.
    - The final active administrator cannot be deleted.
    - Personal records and authentication sessions are removed through
      database-enforced cascading foreign keys.
    - The entire operation commits atomically or is rolled back.

    Shared catalog records and unrelated user accounts are preserved.
    """

    try:
        user_id = user.id
        auth_session_id = auth_session.id

        if auth_session.user_id != user_id:
            raise InvalidAccountDeletionSessionError("Authentication session is invalid.")

        original_password_hash = user.password_hash
        current_password = data.current_password.get_secret_value()

        if not verify_password(
            current_password,
            original_password_hash,
        ):
            raise InvalidCurrentPasswordError("Current password is incorrect.")

        repository = AuthSessionRepository(session)

        valid_session = repository.ensure_active_for_management(
            session_id=auth_session_id,
            user_id=user_id,
            now=datetime.now(UTC),
        )

        if not valid_session:
            raise InvalidAccountDeletionSessionError("Authentication session is no longer valid.")

        # The conditional session UPDATE holds SQLite's write reservation.
        # Previously loaded ORM entities may contain stale account data.
        session.expire_all()

        current_user = session.get(User, user_id)
        current_auth_session = repository.get_by_id(auth_session_id)

        if (
            current_auth_session is None
            or current_auth_session.user_id != user_id
            or current_auth_session.revoked_at is not None
            or normalize_datetime(current_auth_session.expires_at) <= datetime.now(UTC)
        ):
            raise InvalidAccountDeletionSessionError("Authentication session is no longer valid.")

        if current_user is None or not current_user.is_active:
            raise InvalidAccountDeletionSessionError("Account is no longer active.")

        if current_user.password_hash != original_password_hash:
            raise InvalidCurrentPasswordError("Current password is incorrect.")

        ensure_administrator_can_be_removed(
            session=session,
            user=current_user,
        )
        # Prevent cascading changes across account ownership boundaries.
        ensure_account_deletion_integrity(
            session=session,
            user_id=user_id,
        )

        # Database foreign keys remove all owned personal records,
        # authentication sessions, and dependent associations.
        session.delete(current_user)

        session.commit()

    except Exception:
        session.rollback()
        raise
