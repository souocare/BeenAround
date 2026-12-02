"""Shared business rules for preserving instance administration."""

from sqlalchemy.orm import Session

from app.models.user import User
from app.repositories.users import count_active_administrators


class LastActiveAdministratorError(Exception):
    """The operation would leave the instance without an active administrator."""


def ensure_administrator_can_be_removed(
    *,
    session: Session,
    user: User,
) -> None:
    """Prevent operations that remove the final active administrator.

    The caller must hold the database write reservation and provide
    a user whose account state has been revalidated within that
    transaction.

    This policy applies to account deletion, deactivation, and
    administrator privilege removal.
    """

    if not user.is_active or not user.is_admin:
        return

    if count_active_administrators(session) <= 1:
        raise LastActiveAdministratorError(
            "The instance must retain at least one active administrator."
        )
