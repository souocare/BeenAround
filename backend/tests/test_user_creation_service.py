"""Tests for shared user account creation."""

from collections.abc import Generator
from pathlib import Path
from unittest.mock import patch
from uuid import UUID

import pytest
from sqlalchemy import func, select, text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.security import verify_password
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession
from app.models.user import User
from app.services.user_creation import (
    UserIdentityConflictError,
    create_user,
)


TEST_PASSWORD = "strong-test-password-123"


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Provide an isolated file-backed SQLite database."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'user_creation.db'}")

    User.__table__.create(engine)
    AuthSession.__table__.create(engine)

    try:
        yield engine

    finally:
        engine.dispose()


@pytest.fixture
def seeded_engine(
    database_engine: Engine,
) -> Engine:
    """Provide existing active and inactive account identities."""

    with Session(database_engine) as session:
        session.add_all(
            [
                User(
                    username="existing_user",
                    email="existing@example.com",
                    display_name="Existing User",
                    password_hash="existing-password-hash",
                    is_active=True,
                    is_admin=False,
                ),
                User(
                    username="inactive_user",
                    email="inactive@example.com",
                    display_name="Inactive User",
                    password_hash="inactive-password-hash",
                    is_active=False,
                    is_admin=False,
                ),
            ]
        )

        session.commit()

    return database_engine


def count_users(session: Session) -> int:
    return session.scalar(select(func.count()).select_from(User)) or 0


def create_test_user(
    session: Session,
    *,
    username: str = "new_user",
    email: str | None = "new@example.com",
    display_name: str | None = "New User",
    password: str = TEST_PASSWORD,
    is_active: bool = True,
    is_admin: bool = False,
) -> User:
    """Invoke the shared service within a SQLite write transaction."""

    return create_user(
        session=session,
        username=username,
        email=email,
        display_name=display_name,
        password=password,
        is_active=is_active,
        is_admin=is_admin,
    )


def test_create_user_returns_persistent_user(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(session)

        assert isinstance(user.id, UUID)
        assert user.username == "new_user"
        assert user.email == "new@example.com"
        assert user.display_name == "New User"
        assert user.is_active is True
        assert user.is_admin is False
        assert user.created_at is not None
        assert user.updated_at is not None

        assert session.get(User, user.id) is user

        user_id = user.id

        session.commit()

    with Session(database_engine) as session:
        persisted = session.get(User, user_id)

        assert persisted is not None
        assert persisted.username == "new_user"
        assert persisted.email == "new@example.com"
        assert persisted.display_name == "New User"


@pytest.mark.parametrize(
    ("is_active", "is_admin"),
    [
        (True, False),
        (True, True),
        (False, False),
        (False, True),
    ],
)
def test_create_user_preserves_explicit_privileges(
    database_engine: Engine,
    is_active: bool,
    is_admin: bool,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(
            session,
            is_active=is_active,
            is_admin=is_admin,
        )

        user_id = user.id

        session.commit()

    with Session(database_engine) as session:
        persisted = session.get(User, user_id)

        assert persisted is not None
        assert persisted.is_active is is_active
        assert persisted.is_admin is is_admin


@pytest.mark.parametrize(
    ("email", "display_name"),
    [
        (None, "New User"),
        ("new@example.com", None),
        (None, None),
    ],
)
def test_create_user_supports_optional_identity_fields(
    database_engine: Engine,
    email: str | None,
    display_name: str | None,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(
            session,
            email=email,
            display_name=display_name,
        )

        user_id = user.id

        session.commit()

    with Session(database_engine) as session:
        persisted = session.get(User, user_id)

        assert persisted is not None
        assert persisted.email == email
        assert persisted.display_name == display_name


def test_multiple_users_can_be_created_without_email(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        first = create_test_user(
            session,
            username="first_user",
            email=None,
        )

        second = create_test_user(
            session,
            username="second_user",
            email=None,
        )

        assert first.id != second.id

        session.commit()

    with Session(database_engine) as session:
        assert count_users(session) == 2


def test_password_is_stored_as_argon2id_hash(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(session)

        assert user.password_hash != TEST_PASSWORD
        assert user.password_hash.startswith("$argon2id$")
        assert verify_password(TEST_PASSWORD, user.password_hash)

        assert not verify_password(
            "incorrect-password",
            user.password_hash,
        )

        user_id = user.id

        session.commit()

    with Session(database_engine) as session:
        persisted = session.get(User, user_id)

        assert persisted is not None
        assert verify_password(
            TEST_PASSWORD,
            persisted.password_hash,
        )


def test_password_hashes_use_independent_salts(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        first = create_test_user(
            session,
            username="first_user",
            email=None,
        )

        second = create_test_user(
            session,
            username="second_user",
            email=None,
        )

        assert first.password_hash != second.password_hash

        assert verify_password(
            TEST_PASSWORD,
            first.password_hash,
        )

        assert verify_password(
            TEST_PASSWORD,
            second.password_hash,
        )

        session.commit()


def test_password_whitespace_is_preserved(
    database_engine: Engine,
) -> None:
    password = "  strong-password-123  "

    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(
            session,
            password=password,
        )

        assert verify_password(password, user.password_hash)

        assert not verify_password(
            password.strip(),
            user.password_hash,
        )

        session.commit()


@pytest.mark.parametrize(
    ("username", "email", "expected_field"),
    [
        (
            "existing_user",
            "new@example.com",
            "username",
        ),
        (
            "new_user",
            "existing@example.com",
            "email",
        ),
        (
            "EXISTING_USER",
            "new@example.com",
            "username",
        ),
        (
            "new_user",
            "EXISTING@EXAMPLE.COM",
            "email",
        ),
        (
            "inactive_user",
            "new@example.com",
            "username",
        ),
        (
            "new_user",
            "inactive@example.com",
            "email",
        ),
        (
            "existing_user",
            "existing@example.com",
            "username",
        ),
    ],
    ids=[
        "duplicate-username",
        "duplicate-email",
        "case-insensitive-username",
        "case-insensitive-email",
        "inactive-username",
        "inactive-email",
        "username-conflict-precedence",
    ],
)
def test_existing_identity_conflicts_are_rejected(
    seeded_engine: Engine,
    username: str,
    email: str,
    expected_field: str,
) -> None:
    with Session(seeded_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        with pytest.raises(UserIdentityConflictError) as captured:
            create_test_user(
                session,
                username=username,
                email=email,
            )

        assert captured.value.field == expected_field

        assert str(captured.value) == ("Username or email already exists.")

        assert count_users(session) == 2

        session.rollback()

    with Session(seeded_engine) as session:
        assert count_users(session) == 2


@pytest.mark.parametrize(
    ("username", "email"),
    [
        ("existing_user", "new@example.com"),
        ("new_user", "existing@example.com"),
    ],
)
def test_known_conflicts_do_not_hash_password(
    seeded_engine: Engine,
    username: str,
    email: str,
) -> None:
    with Session(seeded_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        with patch("app.services.user_creation.hash_password") as mocked_hash:
            with pytest.raises(UserIdentityConflictError):
                create_test_user(
                    session,
                    username=username,
                    email=email,
                )

        mocked_hash.assert_not_called()

        session.rollback()


@pytest.mark.parametrize(
    ("username", "email", "expected_field"),
    [
        (
            "existing_user",
            "new@example.com",
            "username",
        ),
        (
            "new_user",
            "existing@example.com",
            "email",
        ),
    ],
)
def test_database_uniqueness_violations_are_translated(
    seeded_engine: Engine,
    username: str,
    email: str,
    expected_field: str,
) -> None:
    """Database constraints remain authoritative after preflight checks."""

    with Session(seeded_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        # Bypass the application-level lookup to exercise the actual
        # database uniqueness constraint and its error translation.
        with patch(
            "app.services.user_creation.get_user_by_login",
            return_value=None,
        ):
            with pytest.raises(UserIdentityConflictError) as captured:
                create_test_user(
                    session,
                    username=username,
                    email=email,
                )

        assert captured.value.field == expected_field

        assert isinstance(
            captured.value.__cause__,
            IntegrityError,
        )

        # A failed flush must be rolled back by the caller.
        assert session.is_active is False

        session.rollback()

        assert session.is_active is True

    with Session(seeded_engine) as session:
        assert count_users(session) == 2


def test_unrelated_integrity_failure_is_not_translated(
    database_engine: Engine,
) -> None:
    with database_engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_user_creation
                BEFORE INSERT ON users
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'User creation rejected by test'
                    );
                END
                """
            )
        )

    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        with pytest.raises(IntegrityError):
            create_test_user(session)

        assert session.is_active is False

        session.rollback()

    with Session(database_engine) as session:
        assert count_users(session) == 0


def test_password_hashing_failure_is_propagated(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        with patch(
            "app.services.user_creation.hash_password",
            side_effect=RuntimeError("Hashing failed"),
        ):
            with pytest.raises(
                RuntimeError,
                match="Hashing failed",
            ):
                create_test_user(session)

        assert count_users(session) == 0

        session.rollback()

    with Session(database_engine) as session:
        assert count_users(session) == 0


def test_create_user_does_not_commit_transaction(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(session)

        assert user.id is not None
        assert session.in_transaction()
        assert count_users(session) == 1

        # An independent database connection cannot see the
        # uncommitted account.
        with Session(database_engine) as observer:
            assert count_users(observer) == 0

        session.commit()

    with Session(database_engine) as observer:
        assert count_users(observer) == 1


def test_caller_can_roll_back_created_user(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        user = create_test_user(session)

        user_id = user.id

        assert session.get(User, user_id) is not None

        session.rollback()

    with Session(database_engine) as session:
        assert session.get(User, user_id) is None
        assert count_users(session) == 0


def test_create_user_does_not_roll_back_existing_work(
    seeded_engine: Engine,
) -> None:
    with Session(seeded_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        first = create_test_user(
            session,
            username="first_user",
            email="first@example.com",
        )

        first_id = first.id

        with pytest.raises(UserIdentityConflictError):
            create_test_user(
                session,
                username="existing_user",
            )

        # A preflight identity conflict must not roll back
        # previously staged work belonging to the caller.
        assert session.in_transaction()
        assert session.get(User, first_id) is not None
        assert count_users(session) == 3

        session.commit()

    with Session(seeded_engine) as session:
        assert session.get(User, first_id) is not None
        assert count_users(session) == 3


def test_caller_can_roll_back_multiple_created_users(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        create_test_user(
            session,
            username="first_user",
            email=None,
        )

        create_test_user(
            session,
            username="second_user",
            email=None,
        )

        assert count_users(session) == 2

        session.rollback()

    with Session(database_engine) as session:
        assert count_users(session) == 0


def test_duplicate_identity_within_same_transaction_is_rejected(
    database_engine: Engine,
) -> None:
    with Session(
        database_engine,
        autoflush=False,
    ) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        create_test_user(session)

        with pytest.raises(UserIdentityConflictError) as captured:
            create_test_user(
                session,
                email="different@example.com",
            )

        assert captured.value.field == "username"

        assert count_users(session) == 1

        session.rollback()

    with Session(database_engine) as session:
        assert count_users(session) == 0


def test_create_user_does_not_create_authentication_sessions(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))

        create_test_user(session)

        session.commit()

    with Session(database_engine) as session:
        assert count_users(session) == 1

        session_count = session.scalar(select(func.count()).select_from(AuthSession))

        assert session_count == 0
