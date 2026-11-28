"""Shared transactional authorization for administrative operations."""

from datetime import datetime
from uuid import UUID

from sqlalchemy import update
from sqlalchemy.orm import Session

from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository


class InvalidActingAdministratorError(Exception):
    """The acting account is no longer an active administrator."""


class InvalidActingAdministratorSessionError(Exception):
    """The authentication session authorizing the operation is invalid."""


def _ensure_acting_administrator(
    *,
    session: Session,
    administrator_id: UUID,
) -> None:
    """Revalidate administrator privileges within the write transaction."""

    result = session.execute(
        update(User)
        .where(
            User.id == administrator_id,
            User.is_active.is_(True),
            User.is_admin.is_(True),
        )
        .values(
            is_admin=User.is_admin,
            updated_at=User.updated_at,
        )
        .execution_options(synchronize_session=False)
    )

    if result.rowcount != 1:
        raise InvalidActingAdministratorError(
            "Administrator access is no longer valid."
        )


def _ensure_acting_administrator_session(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    now: datetime,
) -> None:
    """Acquire SQLite's write reservation and validate the acting session."""

    repository = AuthSessionRepository(session)

    valid = repository.ensure_active_for_management(
        session_id=auth_session_id,
        user_id=administrator_id,
        now=now,
    )

    if not valid:
        raise InvalidActingAdministratorSessionError(
            "Authentication session is no longer valid."
        )


def authorize_admin_mutation(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    now: datetime,
) -> None:
    """Authorize an administrative mutation within its database transaction.

    The acting authentication session is validated first using a
    conditional UPDATE, which acquires SQLite's write reservation.

    Administrator privileges are then revalidated while the
    transaction holds that reservation.

    Neither authorization UPDATE modifies business data or timestamps.

    The caller must keep the transaction open until the administrative
    operation completes and is responsible for committing or rolling
    back the transaction.

    ORM entities loaded before authorization may contain stale data.
    Callers must refresh or expire those entities before evaluating
    business rules that depend on their current state.
    """

    _ensure_acting_administrator_session(
        session=session,
        administrator_id=administrator_id,
        auth_session_id=auth_session_id,
        now=now,
    )

    _ensure_acting_administrator(
        session=session,
        administrator_id=administrator_id,
    )