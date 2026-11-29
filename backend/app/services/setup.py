"""Application services for first-run instance setup."""

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.models.user import User
from app.repositories.users import any_users_exist
from app.schemas.setup import SetupRequest
from app.services.user_creation import create_user


class SetupAlreadyCompletedError(Exception):
    """Raised when the initial administrator already exists."""


def is_setup_required(session: Session) -> bool:
    """Return whether the instance requires initial setup."""

    return not any_users_exist(session)


def create_initial_admin(session: Session, data: SetupRequest) -> User:
    """Create the first administrator atomically on SQLite.

    The write reservation serializes concurrent setup attempts.

    Initial setup always creates an active administrator,
    independently of the public registration policy.
    """

    try:
        session.execute(text("BEGIN IMMEDIATE"))

        if any_users_exist(session):
            raise SetupAlreadyCompletedError

        user = create_user(
            session=session,
            username=data.username,
            email=data.email,
            display_name=data.display_name,
            password=data.password,
            is_active=True,
            is_admin=True,
        )

        session.commit()

        return user

    except Exception:
        session.rollback()
        raise