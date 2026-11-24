"""Concurrency and transaction safety tests for account updates."""

from collections.abc import Generator
from concurrent.futures import (
    ThreadPoolExecutor,
    TimeoutError as FutureTimeoutError,
)
from pathlib import Path
from threading import Event

import pytest
from sqlalchemy import text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.user import User
from app.schemas.account import AccountUpdateRequest
from app.services.account import AccountConflictError, update_account


@pytest.fixture
def database_engine(tmp_path: Path) -> Generator[Engine, None, None]:
    """Provide a file-backed SQLite database for independent connections."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'account_concurrency.db'}")

    Base.metadata.create_all(engine)

    yield engine

    engine.dispose()


@pytest.fixture
def user_ids(database_engine: Engine):
    """Create two independent accounts."""

    with Session(database_engine) as session:
        first = User(
            username="first",
            email="first@example.com",
            display_name="First User",
            password_hash="test-hash",
        )

        second = User(
            username="second",
            email="second@example.com",
            display_name="Second User",
            password_hash="test-hash",
        )

        session.add_all([first, second])
        session.commit()

        return first.id, second.id


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("username", "shared_username"),
        ("email", "shared@example.com"),
    ],
)
def test_concurrent_identity_updates_preserve_uniqueness(
    database_engine: Engine,
    user_ids,
    field: str,
    value: str,
) -> None:
    """A competing writer must not claim an identity already committed."""

    first_id, second_id = user_ids

    worker_ready = Event()
    allow_worker_update = Event()

    def competing_update() -> None:
        with Session(database_engine) as session:
            user = session.get(User, second_id)
            assert user is not None

            worker_ready.set()

            if not allow_worker_update.wait(timeout=10):
                raise TimeoutError("Competing writer was not released.")

            update_account(
                session=session,
                user=user,
                data=AccountUpdateRequest.model_validate({field: value}),
            )

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(competing_update)

        try:
            assert worker_ready.wait(timeout=10)

            with Session(database_engine) as session:
                first = session.get(User, first_id)
                assert first is not None

                setattr(first, field, value)

                # Persist the first update while keeping its write
                # transaction open.
                session.flush()

                allow_worker_update.set()

                # The competing writer cannot complete while the first
                # transaction holds SQLite's write reservation.
                with pytest.raises(FutureTimeoutError):
                    future.result(timeout=0.2)

                session.commit()

            # Once the first transaction commits, the second writer
            # must fail against the database UNIQUE constraint.
            with pytest.raises(AccountConflictError) as exc:
                future.result(timeout=10)

            assert exc.value.field == field

        finally:
            allow_worker_update.set()

    with Session(database_engine) as session:
        first = session.get(User, first_id)
        second = session.get(User, second_id)

        assert first is not None
        assert second is not None

        assert getattr(first, field) == value

        if field == "username":
            assert second.username == "second"
        else:
            assert second.email == "second@example.com"


def test_session_can_be_reused_after_identity_conflict(
    database_engine: Engine,
    user_ids,
) -> None:
    """A handled uniqueness conflict leaves the session usable."""

    first_id, second_id = user_ids

    with Session(database_engine) as session:
        second = session.get(User, second_id)

        assert second is not None

        with pytest.raises(AccountConflictError) as exc:
            update_account(
                session=session,
                user=second,
                data=AccountUpdateRequest(username="first"),
            )

        assert exc.value.field == "username"

        # The same session must support a subsequent valid update.
        updated = update_account(
            session=session,
            user=second,
            data=AccountUpdateRequest(
                username="recovered_user",
                display_name="Recovered User",
            ),
        )

        assert updated.username == "recovered_user"
        assert updated.display_name == "Recovered User"

    with Session(database_engine) as session:
        first = session.get(User, first_id)
        second = session.get(User, second_id)

        assert first is not None
        assert second is not None

        assert first.username == "first"
        assert second.username == "recovered_user"
        assert second.display_name == "Recovered User"


def test_unrelated_integrity_error_is_not_misclassified(
    database_engine: Engine,
    user_ids,
) -> None:
    """Unexpected integrity violations remain SQLAlchemy errors."""

    _, second_id = user_ids

    # Create a test-only SQLite trigger that rejects a particular
    # update with a constraint error unrelated to identity uniqueness.
    with database_engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_blocked_display_name
                BEFORE UPDATE OF display_name ON users
                WHEN NEW.display_name = 'Blocked'
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'Display name rejected by test constraint'
                    );
                END
                """
            )
        )

    try:
        with Session(database_engine) as session:
            second = session.get(User, second_id)

            assert second is not None

            with pytest.raises(IntegrityError) as exc:
                update_account(
                    session=session,
                    user=second,
                    data=AccountUpdateRequest(
                        display_name="Blocked",
                    ),
                )

            assert "Display name rejected by test constraint" in str(exc.value)

            # Rollback must restore the original persisted state.
            session.refresh(second)

            assert second.display_name == "Second User"

    finally:
        with database_engine.begin() as connection:
            connection.execute(text("DROP TRIGGER IF EXISTS reject_blocked_display_name"))
