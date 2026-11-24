"""Tests for authenticated account update operations."""

from collections.abc import Generator
from pathlib import Path

import pytest
from sqlalchemy import select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.user import User
from app.schemas.account import AccountUpdateRequest
from app.services.account import (
    AccountConflictError,
    update_account,
)


@pytest.fixture
def database_engine(tmp_path: Path) -> Generator[Engine, None, None]:
    """Provide an isolated SQLite database."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'account_service.db'}")

    Base.metadata.create_all(engine)

    yield engine

    engine.dispose()


def make_user(
    username: str,
    *,
    email: str | None = None,
    display_name: str | None = None,
) -> User:
    return User(
        username=username,
        email=email,
        display_name=display_name,
        password_hash="test-hash-not-a-real-password",
    )


def test_update_username_preserves_other_fields(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user(
            "original",
            email="original@example.com",
            display_name="Original Name",
        )

        session.add(user)
        session.commit()

        user_id = user.id

        updated = update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(username="  UPDATED  "),
        )

        assert updated.id == user_id
        assert updated.username == "updated"
        assert updated.email == "original@example.com"
        assert updated.display_name == "Original Name"

    with Session(database_engine) as session:
        saved = session.get(User, user_id)

        assert saved is not None
        assert saved.username == "updated"


def test_update_email(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user("goncalo")

        session.add(user)
        session.commit()

        user_id = user.id

        update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(
                email="  GONCALO@EXAMPLE.COM  ",
            ),
        )

    with Session(database_engine) as session:
        saved = session.get(User, user_id)

        assert saved is not None
        assert saved.email == "goncalo@example.com"


def test_remove_email(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user(
            "goncalo",
            email="goncalo@example.com",
        )

        session.add(user)
        session.commit()

        user_id = user.id

        update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(email=None),
        )

    with Session(database_engine) as session:
        saved = session.get(User, user_id)

        assert saved is not None
        assert saved.email is None


def test_remove_display_name(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user(
            "goncalo",
            display_name="Gonçalo",
        )

        session.add(user)
        session.commit()

        user_id = user.id

        update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(display_name=None),
        )

    with Session(database_engine) as session:
        saved = session.get(User, user_id)

        assert saved is not None
        assert saved.display_name is None


def test_empty_update_does_not_modify_account(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user(
            "goncalo",
            email="goncalo@example.com",
            display_name="Gonçalo",
        )

        session.add(user)
        session.commit()

        original_updated_at = user.updated_at

        updated = update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(),
        )

        assert updated.username == "goncalo"
        assert updated.email == "goncalo@example.com"
        assert updated.display_name == "Gonçalo"
        assert updated.updated_at == original_updated_at


def test_unchanged_values_are_accepted(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user(
            "goncalo",
            email="goncalo@example.com",
        )

        session.add(user)
        session.commit()

        original_updated_at = user.updated_at

        updated = update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(
                username="GONCALO",
                email="GONCALO@EXAMPLE.COM",
            ),
        )

        assert updated.username == "goncalo"
        assert updated.email == "goncalo@example.com"
        assert updated.updated_at == original_updated_at


def test_duplicate_username_is_rejected(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        first = make_user("first")
        second = make_user("second")

        session.add_all([first, second])
        session.commit()

        second_id = second.id

        with pytest.raises(
            AccountConflictError,
            match="Username is already in use",
        ) as exc:
            update_account(
                session=session,
                user=second,
                data=AccountUpdateRequest(username="first"),
            )

        assert exc.value.field == "username"

    with Session(database_engine) as session:
        saved = session.get(User, second_id)

        assert saved is not None
        assert saved.username == "second"


def test_duplicate_email_is_rejected(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        first = make_user(
            "first",
            email="first@example.com",
        )

        second = make_user(
            "second",
            email="second@example.com",
        )

        session.add_all([first, second])
        session.commit()

        second_id = second.id

        with pytest.raises(
            AccountConflictError,
            match="Email is already in use",
        ) as exc:
            update_account(
                session=session,
                user=second,
                data=AccountUpdateRequest(
                    email="FIRST@EXAMPLE.COM",
                ),
            )

        assert exc.value.field == "email"

    with Session(database_engine) as session:
        saved = session.get(User, second_id)

        assert saved is not None
        assert saved.email == "second@example.com"


def test_conflicting_update_rolls_back_all_changes(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        first = make_user("first")

        second = make_user(
            "second",
            display_name="Original",
        )

        session.add_all([first, second])
        session.commit()

        second_id = second.id

        with pytest.raises(AccountConflictError):
            update_account(
                session=session,
                user=second,
                data=AccountUpdateRequest(
                    username="first",
                    display_name="Changed",
                ),
            )

    with Session(database_engine) as session:
        saved = session.get(User, second_id)

        assert saved is not None
        assert saved.username == "second"
        assert saved.display_name == "Original"


def test_update_does_not_modify_other_accounts(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        first = make_user(
            "first",
            display_name="First User",
        )

        second = make_user(
            "second",
            display_name="Second User",
        )

        session.add_all([first, second])
        session.commit()

        first_id = first.id
        second_id = second.id

        update_account(
            session=session,
            user=first,
            data=AccountUpdateRequest(
                display_name="Updated First User",
            ),
        )

    with Session(database_engine) as session:
        saved_first = session.get(User, first_id)
        saved_second = session.get(User, second_id)

        assert saved_first is not None
        assert saved_second is not None

        assert saved_first.display_name == "Updated First User"
        assert saved_second.display_name == "Second User"


def test_update_preserves_administrative_fields(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user("admin")
        user.is_admin = True

        session.add(user)
        session.commit()

        user_id = user.id

        update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(
                display_name="Updated Admin",
            ),
        )

    with Session(database_engine) as session:
        saved = session.get(User, user_id)

        assert saved is not None
        assert saved.is_admin is True
        assert saved.is_active is True


def test_update_is_persisted_across_sessions(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        user = make_user("goncalo")

        session.add(user)
        session.commit()

        user_id = user.id

        update_account(
            session=session,
            user=user,
            data=AccountUpdateRequest(
                username="new_username",
                email="new@example.com",
                display_name="New Name",
            ),
        )

    with Session(database_engine) as session:
        saved = session.scalar(select(User).where(User.id == user_id))

        assert saved is not None
        assert saved.username == "new_username"
        assert saved.email == "new@example.com"
        assert saved.display_name == "New Name"
