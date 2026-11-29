"""Tests for persistence-level user identity conflict detection."""

from collections.abc import Generator
from pathlib import Path
from sqlite3 import IntegrityError as SQLiteIntegrityError

import pytest
from sqlalchemy import text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.db.session import create_database_engine
from app.models.user import User
from app.repositories.user_identity import get_conflicting_identity_field


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Provide an isolated SQLite database containing user accounts."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'user_identity.db'}"
    )

    User.__table__.create(engine)

    with Session(engine) as session:
        session.add_all(
            [
                User(
                    username="existing_user",
                    email="existing@example.com",
                    display_name="Existing User",
                    password_hash="existing-password-hash",
                ),
                User(
                    username="another_user",
                    email="another@example.com",
                    display_name="Another User",
                    password_hash="another-password-hash",
                ),
            ]
        )

        session.commit()

    try:
        yield engine

    finally:
        engine.dispose()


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
def test_detects_identity_conflict_during_insert(
    database_engine: Engine,
    username: str,
    email: str,
    expected_field: str,
) -> None:
    with Session(database_engine) as session:
        session.add(
            User(
                username=username,
                email=email,
                password_hash="test-password-hash",
            )
        )

        with pytest.raises(IntegrityError) as captured:
            session.flush()

        assert (
            get_conflicting_identity_field(captured.value)
            == expected_field
        )

        session.rollback()


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("username", "existing_user"),
        ("email", "existing@example.com"),
    ],
)
def test_detects_identity_conflict_during_update(
    database_engine: Engine,
    field: str,
    value: str,
) -> None:
    statement = {
        "username": (
            "UPDATE users "
            "SET username = :value "
            "WHERE username = 'another_user'"
        ),
        "email": (
            "UPDATE users "
            "SET email = :value "
            "WHERE username = 'another_user'"
        ),
    }[field]

    with Session(database_engine) as session:
        with pytest.raises(IntegrityError) as captured:
            session.execute(
                text(statement),
                {"value": value},
            )

        assert (
            get_conflicting_identity_field(captured.value)
            == field
        )

        session.rollback()


def test_primary_key_conflict_is_not_identity_conflict(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        with pytest.raises(IntegrityError) as captured:
            session.execute(
                text(
                    """
                    INSERT INTO users (
                        id,
                        username,
                        password_hash
                    )
                    SELECT
                        id,
                        'new_user',
                        'test-password-hash'
                    FROM users
                    WHERE username = 'existing_user'
                    """
                )
            )

        assert (
            get_conflicting_identity_field(captured.value)
            is None
        )

        session.rollback()


@pytest.mark.parametrize(
    "statement",
    [
        """
        UPDATE users
        SET username = NULL
        WHERE username = 'existing_user'
        """,
        """
        UPDATE users
        SET password_hash = NULL
        WHERE username = 'existing_user'
        """,
    ],
    ids=[
        "null-username",
        "null-password-hash",
    ],
)
def test_not_null_violation_is_not_identity_conflict(
    database_engine: Engine,
    statement: str,
) -> None:
    with Session(database_engine) as session:
        with pytest.raises(IntegrityError) as captured:
            session.execute(text(statement))

        assert (
            get_conflicting_identity_field(captured.value)
            is None
        )

        session.rollback()


@pytest.mark.parametrize(
    ("create_table", "initial_insert", "invalid_insert"),
    [
        (
            """
            CREATE TABLE unrelated_accounts (
                username TEXT UNIQUE
            )
            """,
            """
            INSERT INTO unrelated_accounts
            VALUES ('existing_user')
            """,
            """
            INSERT INTO unrelated_accounts
            VALUES ('existing_user')
            """,
        ),
        (
            """
            CREATE TABLE unrelated_records (
                user_id TEXT REFERENCES users(id)
            )
            """,
            None,
            """
            INSERT INTO unrelated_records
            VALUES ('missing-user-id')
            """,
        ),
        (
            """
            CREATE TABLE unrelated_settings (
                value INTEGER CHECK (value >= 0)
            )
            """,
            None,
            """
            INSERT INTO unrelated_settings
            VALUES (-1)
            """,
        ),
        (
            """
            CREATE TABLE unrelated_identities (
                username TEXT,
                email TEXT,
                UNIQUE (username, email)
            )
            """,
            """
            INSERT INTO unrelated_identities
            VALUES ('example', 'example@example.com')
            """,
            """
            INSERT INTO unrelated_identities
            VALUES ('example', 'example@example.com')
            """,
        ),
    ],
    ids=[
        "unrelated-unique",
        "foreign-key",
        "check-constraint",
        "composite-unique",
    ],
)
def test_unrelated_constraints_are_not_identity_conflicts(
    database_engine: Engine,
    create_table: str,
    initial_insert: str | None,
    invalid_insert: str,
) -> None:
    with database_engine.begin() as connection:
        connection.execute(text(create_table))

        if initial_insert is not None:
            connection.execute(text(initial_insert))

    with Session(database_engine) as session:
        with pytest.raises(IntegrityError) as captured:
            session.execute(text(invalid_insert))

        assert (
            get_conflicting_identity_field(captured.value)
            is None
        )

        session.rollback()


def test_trigger_cannot_be_mistaken_for_identity_conflict(
    database_engine: Engine,
) -> None:
    """Even a matching message must have the correct SQLite error code."""

    with database_engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_test_user
                BEFORE INSERT ON users
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'UNIQUE constraint failed: users.username'
                    );
                END
                """
            )
        )

    with Session(database_engine) as session:
        session.add(
            User(
                username="new_user",
                password_hash="test-password-hash",
            )
        )

        with pytest.raises(IntegrityError) as captured:
            session.flush()

        assert (
            get_conflicting_identity_field(captured.value)
            is None
        )

        session.rollback()


def test_non_sqlite_error_is_not_identity_conflict() -> None:
    error = IntegrityError(
        "INSERT INTO users",
        {},
        RuntimeError(
            "UNIQUE constraint failed: users.username"
        ),
    )

    assert get_conflicting_identity_field(error) is None


def test_sqlite_error_without_metadata_is_not_identity_conflict() -> None:
    original = SQLiteIntegrityError(
        "UNIQUE constraint failed: users.username"
    )

    error = IntegrityError(
        "INSERT INTO users",
        {},
        original,
    )

    assert get_conflicting_identity_field(error) is None


@pytest.mark.parametrize(
    "message",
    [
        "UNIQUE constraint failed: users.username_extra",
        "UNIQUE constraint failed: users.email_extra",
        "UNIQUE constraint failed: users.username, users.email",
        "UNIQUE constraint failed: other_users.username",
        "UNIQUE constraint failed: users.id",
        "Unexpected database integrity failure",
    ],
)
def test_unrecognized_unique_constraint_message_is_not_identity_conflict(
    message: str,
) -> None:
    original = SQLiteIntegrityError(message)
    original.sqlite_errorname = "SQLITE_CONSTRAINT_UNIQUE"

    error = IntegrityError(
        "INSERT INTO users",
        {},
        original,
    )

    assert get_conflicting_identity_field(error) is None


def test_multiple_users_can_have_null_email(
    database_engine: Engine,
) -> None:
    with Session(database_engine) as session:
        first = User(
            username="without_email_one",
            email=None,
            password_hash="test-password-hash",
        )

        second = User(
            username="without_email_two",
            email=None,
            password_hash="test-password-hash",
        )

        session.add_all([first, second])
        session.flush()

        assert first.id is not None
        assert second.id is not None
        assert first.id != second.id

        session.commit()