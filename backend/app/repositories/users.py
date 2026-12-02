from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.models.user import User


def any_users_exist(session: Session) -> bool:
    """Return whether at least one account exists."""
    return session.scalar(select(User.id).limit(1)) is not None


def count_active_administrators(session: Session) -> int:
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


def add_user(session: Session, user: User) -> None:
    """Stage a user for persistence."""
    session.add(user)


def get_user_by_login(
    session: Session,
    login: str,
) -> User | None:
    """Find a user by normalized username or email."""
    normalized_login = login.strip().lower()

    if not normalized_login:
        return None

    return session.scalar(
        select(User).where(
            or_(
                func.lower(User.username) == normalized_login,
                func.lower(User.email) == normalized_login,
            )
        )
    )


def list_users(
    session: Session,
    *,
    search: str | None = None,
    is_active: bool | None = None,
    is_admin: bool | None = None,
    limit: int = 25,
    offset: int = 0,
) -> tuple[list[User], int]:
    """List registered users with optional filters and stable pagination."""

    conditions = []

    normalized_search = search.strip() if search is not None else ""

    if normalized_search:
        # Escape SQL LIKE wildcards so searches are treated literally.
        escaped_search = (
            normalized_search.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        )

        pattern = f"%{escaped_search}%"

        conditions.append(
            or_(
                User.username.ilike(pattern, escape="\\"),
                User.email.ilike(pattern, escape="\\"),
            )
        )

    if is_active is not None:
        conditions.append(User.is_active.is_(is_active))

    if is_admin is not None:
        conditions.append(User.is_admin.is_(is_admin))

    total = session.scalar(select(func.count()).select_from(User).where(*conditions)) or 0

    users = list(
        session.scalars(
            select(User)
            .where(*conditions)
            .order_by(
                func.lower(User.username),
                User.id,
            )
            .limit(limit)
            .offset(offset)
        ).all()
    )

    return users, total
