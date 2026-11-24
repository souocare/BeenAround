"""Application services for authenticated account management."""

from sqlite3 import IntegrityError as SQLiteIntegrityError

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.models.user import User
from app.schemas.account import AccountUpdateRequest


class AccountConflictError(Exception):
    """A requested account identity conflicts with another account."""

    def __init__(self, field: str) -> None:
        self.field = field

        if field == "username":
            message = "Username is already in use."
        elif field == "email":
            message = "Email is already in use."
        else:
            message = "Account identity conflict."

        super().__init__(message)


def _conflicting_field(error: IntegrityError) -> str | None:
    """Identify known SQLite uniqueness violations for account identity."""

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


def update_account(
    *,
    session: Session,
    user: User,
    data: AccountUpdateRequest,
) -> User:
    """Update editable fields of the authenticated account.

    Only explicitly provided fields are considered.

    Database uniqueness constraints are authoritative. Known identity
    conflicts are translated into domain errors, while unrelated
    integrity failures remain visible.

    The transaction is committed on success and rolled back on failure.
    """

    updates = data.model_dump(exclude_unset=True)

    if not updates:
        return user

    changed = False

    for field, value in updates.items():
        current_value = getattr(user, field)

        if current_value == value:
            continue

        setattr(user, field, value)
        changed = True

    if not changed:
        return user

    try:
        session.commit()

    except IntegrityError as error:
        session.rollback()

        conflicting_field = _conflicting_field(error)

        if conflicting_field is not None:
            raise AccountConflictError(conflicting_field) from error

        raise

    except Exception:
        session.rollback()
        raise

    session.refresh(user)

    return user
