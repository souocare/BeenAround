"""Application services for authenticated account management."""

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.models.user import User
from app.repositories.user_identity import get_conflicting_identity_field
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

        conflicting_field = get_conflicting_identity_field(error)

        if conflicting_field is not None:
            raise AccountConflictError(conflicting_field) from error

        raise

    except Exception:
        session.rollback()
        raise

    session.refresh(user)

    return user