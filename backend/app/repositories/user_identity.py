"""Persistence-level detection of user identity conflicts."""

from sqlite3 import IntegrityError as SQLiteIntegrityError
from typing import Literal

from sqlalchemy.exc import IntegrityError


UserIdentityField = Literal["username", "email"]


def get_conflicting_identity_field(
    error: IntegrityError,
) -> UserIdentityField | None:
    """Identify known SQLite uniqueness violations for user identity.

    Only violations of the username and email uniqueness constraints
    are interpreted as identity conflicts.

    Unrelated integrity failures must remain visible to the caller.
    """

    original = error.orig

    if not isinstance(original, SQLiteIntegrityError):
        return None

    error_name = getattr(original, "sqlite_errorname", None)

    if error_name != "SQLITE_CONSTRAINT_UNIQUE":
        return None

    message = str(original)

    if message == "UNIQUE constraint failed: users.username":
        return "username"

    if message == "UNIQUE constraint failed: users.email":
        return "email"

    return None