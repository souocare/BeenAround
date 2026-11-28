"""Business operations for administrative user management."""

from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.security import hash_password, verify_password
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository
from app.repositories.users import add_user, get_user_by_login
from app.schemas.admin import (
    AdminUserCreateRequest,
    AdminUserPasswordResetRequest,
)
from app.services.admin_authorization import authorize_admin_mutation


class AdminUserAlreadyExistsError(Exception):
    """The requested username or email is already registered."""


class AdminUserNotFoundError(Exception):
    """The requested account does not exist."""


class AdminSelfDeactivationError(Exception):
    """An administrator cannot deactivate their own account."""


class LastActiveAdministratorError(Exception):
    """The operation would leave the instance without an active administrator."""


class AdminSelfDemotionError(Exception):
    """Administrators cannot remove their own administrator privileges."""


class AdminSelfPasswordResetError(Exception):
    """Administrators must use their personal password change workflow."""


class AdminPasswordReuseError(Exception):
    """The new password matches the target user's current password."""


class AdminSelfSessionRevocationError(Exception):
    """Administrators must manage their own sessions through account settings."""


def _count_active_administrators(session: Session) -> int:
    """Count accounts currently eligible to administer the instance."""

    return (
        session.scalar(
            select(func.count(User.id)).where(
                User.is_active.is_(True),
                User.is_admin.is_(True),
            )
        )
        or 0
    )


def create_admin_user(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    data: AdminUserCreateRequest,
) -> User:
    """Create an account through an authorized administrative transaction.

    The acting session and administrator privileges are revalidated
    under SQLite's write reservation before checking identity conflicts
    or persisting the new account.
    """

    try:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=datetime.now(UTC),
        )

        session.expire_all()

        if get_user_by_login(session, data.username) is not None:
            raise AdminUserAlreadyExistsError

        if (
            data.email is not None
            and get_user_by_login(session, data.email) is not None
        ):
            raise AdminUserAlreadyExistsError

        user = User(
            username=data.username,
            email=data.email,
            display_name=data.display_name,
            password_hash=hash_password(data.password.get_secret_value()),
            is_active=data.is_active,
            is_admin=data.is_admin,
        )

        add_user(session, user)

        session.flush()
        session.commit()

        return user

    except IntegrityError as exc:
        session.rollback()
        raise AdminUserAlreadyExistsError from exc

    except Exception:
        session.rollback()
        raise


def set_admin_user_active(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    target_user_id: UUID,
    is_active: bool,
) -> User:
    """Activate or deactivate an account atomically.

    Security guarantees:

    - The acting administrator is revalidated under a SQLite write lock.
    - Self-deactivation is forbidden.
    - The final active administrator cannot be deactivated.
    - Deactivation revokes all target authentication sessions.
    - Account state and session revocations commit atomically.
    - Repeated requests for an existing state are idempotent.
    """

    try:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=datetime.now(UTC),
        )

        session.expire_all()

        user = session.get(User, target_user_id)

        if user is None:
            raise AdminUserNotFoundError("User account not found.")

        if not is_active and user.id == administrator_id:
            raise AdminSelfDeactivationError(
                "Administrators cannot deactivate their own account."
            )

        if user.is_active == is_active:
            session.commit()
            session.refresh(user)
            return user

        if not is_active and user.is_admin:
            if _count_active_administrators(session) <= 1:
                raise LastActiveAdministratorError(
                    "The last active administrator cannot be deactivated."
                )

        user.is_active = is_active

        if not is_active:
            AuthSessionRepository(session).revoke_all_sessions(
                user_id=user.id,
                now=datetime.now(UTC),
            )

        session.commit()

    except Exception:
        session.rollback()
        raise

    session.refresh(user)

    return user


def set_admin_user_privileges(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    target_user_id: UUID,
    is_admin: bool,
) -> User:
    """Grant or revoke administrator privileges atomically.

    Security guarantees:

    - The acting administrator is revalidated under a SQLite write lock.
    - Self-demotion is forbidden.
    - The final active administrator cannot be demoted.
    - Concurrent administrative mutations are serialized on SQLite.
    - Authentication sessions remain valid after privilege changes.
    - Repeated requests for an existing privilege state are idempotent.
    """

    try:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=datetime.now(UTC),
        )

        session.expire_all()

        user = session.get(User, target_user_id)

        if user is None:
            raise AdminUserNotFoundError("User account not found.")

        if not is_admin and user.id == administrator_id:
            raise AdminSelfDemotionError(
                "Administrators cannot remove their own privileges."
            )

        if user.is_admin == is_admin:
            session.commit()
            session.refresh(user)
            return user

        if not is_admin and user.is_admin and user.is_active:
            if _count_active_administrators(session) <= 1:
                raise LastActiveAdministratorError(
                    "The last active administrator cannot be demoted."
                )

        user.is_admin = is_admin

        # Demotion removes administrative capabilities but does not
        # invalidate the user's normal BeenAround authentication.
        session.commit()

    except Exception:
        session.rollback()
        raise

    session.refresh(user)

    return user


def reset_admin_user_password(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    target_user_id: UUID,
    data: AdminUserPasswordResetRequest,
) -> None:
    """Replace another user's password and revoke their sessions atomically.

    Security guarantees:

    - The acting authentication session is revalidated under a SQLite
      write reservation.
    - The acting administrator's privileges are revalidated.
    - Self-reset through administration is forbidden.
    - Password reuse is rejected.
    - The new password is stored as an Argon2id hash.
    - All target Web and Mobile sessions are revoked.
    - The password change and session revocations commit atomically.
    """

    now = datetime.now(UTC)

    try:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=now,
        )

        session.expire_all()

        target = session.get(User, target_user_id)

        if target is None:
            raise AdminUserNotFoundError("User account not found.")

        if target.id == administrator_id:
            raise AdminSelfPasswordResetError(
                "Administrators must change their own password through account settings."
            )

        new_password = data.new_password.get_secret_value()

        if verify_password(
            new_password,
            target.password_hash,
        ):
            raise AdminPasswordReuseError(
                "New password must differ from the current password."
            )

        target.password_hash = hash_password(new_password)

        AuthSessionRepository(session).revoke_all_sessions(
            user_id=target.id,
            now=now,
        )

        session.commit()

    except Exception:
        session.rollback()
        raise


def revoke_admin_user_sessions(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    target_user_id: UUID,
) -> int:
    """Revoke all authentication sessions belonging to another account.

    Security guarantees:

    - The acting authentication session is revalidated under a SQLite
      write reservation.
    - The acting administrator's privileges are revalidated.
    - Administrators cannot revoke their own sessions through this API.
    - Web and Mobile sessions are revoked in one transaction.
    - Repeated revocations are idempotent.
    - Account credentials, status, and privileges remain unchanged.

    Returns the number of sessions newly marked as revoked.
    """

    now = datetime.now(UTC)

    try:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=now,
        )

        session.expire_all()

        target = session.get(User, target_user_id)

        if target is None:
            raise AdminUserNotFoundError("User account not found.")

        if target.id == administrator_id:
            raise AdminSelfSessionRevocationError(
                "Administrators must manage their own sessions through account settings."
            )

        revoked_count = AuthSessionRepository(session).revoke_all_sessions(
            user_id=target.id,
            now=now,
        )

        session.commit()

        return revoked_count

    except Exception:
        session.rollback()
        raise