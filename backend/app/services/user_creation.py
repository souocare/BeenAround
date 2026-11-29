"""Shared application service for creating user accounts."""

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.models.user import User
from app.repositories.user_identity import (
    UserIdentityField,
    get_conflicting_identity_field,
)
from app.repositories.users import add_user, get_user_by_login


class UserIdentityConflictError(Exception):
    """The requested account identity is already registered."""

    def __init__(self, field: UserIdentityField) -> None:
        self.field = field

        super().__init__("Username or email already exists.")


def create_user(
    *,
    session: Session,
    username: str,
    email: str | None,
    display_name: str | None,
    password: str,
    is_active: bool,
    is_admin: bool,
) -> User:
    """Create and flush a user within the caller's transaction.

    The caller must provide validated and normalized identity fields
    and explicitly determine account activation and administrator
    privileges.

    The caller must acquire the appropriate database write reservation
    before invoking this operation and remains responsible for committing
    or rolling back the transaction.

    Known username and email uniqueness violations are translated into
    application-level identity conflicts. Unrelated database failures
    are propagated unchanged.

    This operation does not authorize requests, evaluate registration
    policies, or create authentication sessions.
    """

    if get_user_by_login(session, username) is not None:
        raise UserIdentityConflictError("username")

    if email is not None and get_user_by_login(session, email) is not None:
        raise UserIdentityConflictError("email")

    user = User(
        username=username,
        email=email,
        display_name=display_name,
        password_hash=hash_password(password),
        is_active=is_active,
        is_admin=is_admin,
    )

    add_user(session, user)

    try:
        session.flush()

    except IntegrityError as error:
        conflicting_field = get_conflicting_identity_field(error)

        if conflicting_field is not None:
            raise UserIdentityConflictError(conflicting_field) from error

        raise

    return user
