"""Concurrency and transaction safety tests for account creation."""

from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from threading import Barrier, Event
from unittest.mock import patch
from uuid import UUID

import pytest
from sqlalchemy import func, select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.security import verify_password
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.user import User
from app.schemas.admin import AdminUserCreateRequest
from app.services.admin_authorization import (
    InvalidActingAdministratorError,
    InvalidActingAdministratorSessionError,
)
from app.services.user_administration import (
    AdminUserAlreadyExistsError,
    create_admin_user,
)


WAIT_TIMEOUT = 15

TEST_PASSWORD = "strong-test-password-123"

ORIGINAL_TIMESTAMP = datetime(
    2020,
    1,
    1,
    12,
    0,
    tzinfo=UTC,
)


@dataclass(frozen=True, slots=True)
class AdministratorIdentity:
    """Identify an administrator and their authentication session."""

    user_id: UUID
    session_id: UUID


@dataclass(frozen=True, slots=True)
class ConcurrencyEnvironment:
    """Independent administrators sharing one SQLite database."""

    engine: Engine
    first: AdministratorIdentity
    second: AdministratorIdentity


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Provide independent connections to a file-backed database."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'user_creation_concurrency.db'}"
    )

    User.__table__.create(engine)
    AuthSession.__table__.create(engine)

    try:
        yield engine

    finally:
        engine.dispose()


@pytest.fixture
def environment(
    database_engine: Engine,
) -> ConcurrencyEnvironment:
    """Create two active administrators with independent sessions."""

    with Session(database_engine) as session:
        first_user = User(
            username="first_administrator",
            password_hash="test-password-hash",
            is_active=True,
            is_admin=True,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        second_user = User(
            username="second_administrator",
            password_hash="test-password-hash",
            is_active=True,
            is_admin=True,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        session.add_all(
            [
                first_user,
                second_user,
            ]
        )

        session.flush()

        expires_at = datetime.now(UTC) + timedelta(days=30)

        first_session = AuthSession(
            user_id=first_user.id,
            session_type=AuthSessionType.WEB,
            credential_hash="a" * 64,
            expires_at=expires_at,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        second_session = AuthSession(
            user_id=second_user.id,
            session_type=AuthSessionType.MOBILE,
            credential_hash="b" * 64,
            expires_at=expires_at,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        session.add_all(
            [
                first_session,
                second_session,
            ]
        )

        session.flush()

        first_identity = AdministratorIdentity(
            user_id=first_user.id,
            session_id=first_session.id,
        )

        second_identity = AdministratorIdentity(
            user_id=second_user.id,
            session_id=second_session.id,
        )

        session.commit()

    return ConcurrencyEnvironment(
        engine=database_engine,
        first=first_identity,
        second=second_identity,
    )


def apply_creation(
    session: Session,
    administrator: AdministratorIdentity,
    *,
    username: str,
    email: str | None = None,
) -> User:
    """Create an account using an existing database session."""

    return create_admin_user(
        session=session,
        administrator_id=administrator.user_id,
        auth_session_id=administrator.session_id,
        data=AdminUserCreateRequest(
            username=username,
            email=email,
            password=TEST_PASSWORD,
        ),
    )


def create_account(
    environment: ConcurrencyEnvironment,
    administrator: AdministratorIdentity,
    *,
    username: str,
    email: str | None = None,
) -> UUID:
    """Create an account using an independent database session."""

    with Session(
        environment.engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        user = apply_creation(
            session,
            administrator,
            username=username,
            email=email,
        )

        return user.id


def count_users(environment: ConcurrencyEnvironment) -> int:
    """Count persisted accounts using a fresh database session."""

    with Session(environment.engine) as session:
        return session.scalar(
            select(func.count()).select_from(User)
        ) or 0


def count_auth_sessions(
    environment: ConcurrencyEnvironment,
) -> int:
    """Count persisted authentication sessions."""

    with Session(environment.engine) as session:
        return session.scalar(
            select(func.count()).select_from(AuthSession)
        ) or 0


@pytest.mark.parametrize(
    (
        "first_username",
        "first_email",
        "second_username",
        "second_email",
        "expected_created",
    ),
    [
        pytest.param(
            "new_user",
            "first@example.com",
            "new_user",
            "second@example.com",
            1,
            id="duplicate-username",
        ),
        pytest.param(
            "first_user",
            "shared@example.com",
            "second_user",
            "shared@example.com",
            1,
            id="duplicate-email",
        ),
        pytest.param(
            "new_user",
            "shared@example.com",
            "new_user",
            "shared@example.com",
            1,
            id="duplicate-username-and-email",
        ),
        pytest.param(
            "first_user",
            "first@example.com",
            "second_user",
            "second@example.com",
            2,
            id="distinct-identities",
        ),
        pytest.param(
            "first_user",
            None,
            "second_user",
            None,
            2,
            id="both-without-email",
        ),
        pytest.param(
            "new_user",
            None,
            " NEW_USER ",
            None,
            1,
            id="normalized-duplicate-username",
        ),
        pytest.param(
            "first_user",
            "shared@example.com",
            "second_user",
            " SHARED@EXAMPLE.COM ",
            1,
            id="normalized-duplicate-email",
        ),
    ],
)
def test_concurrent_administrative_account_creation(
    environment: ConcurrencyEnvironment,
    first_username: str,
    first_email: str | None,
    second_username: str,
    second_email: str | None,
    expected_created: int,
) -> None:
    """Concurrent writers must preserve account identity uniqueness."""

    barrier = Barrier(2)

    def attempt_creation(
        administrator: AdministratorIdentity,
        username: str,
        email: str | None,
    ) -> UUID | None:
        with Session(
            environment.engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            barrier.wait(timeout=WAIT_TIMEOUT)

            try:
                user = apply_creation(
                    session,
                    administrator,
                    username=username,
                    email=email,
                )

            except AdminUserAlreadyExistsError:
                assert session.is_active is True
                assert not session.in_transaction()

                return None

            assert not session.in_transaction()

            return user.id

    with ThreadPoolExecutor(max_workers=2) as executor:
        first_future = executor.submit(
            attempt_creation,
            environment.first,
            first_username,
            first_email,
        )

        second_future = executor.submit(
            attempt_creation,
            environment.second,
            second_username,
            second_email,
        )

        results = [
            first_future.result(timeout=WAIT_TIMEOUT),
            second_future.result(timeout=WAIT_TIMEOUT),
        ]

    created_ids = {
        user_id
        for user_id in results
        if user_id is not None
    }

    assert len(created_ids) == expected_created

    assert count_users(environment) == 2 + expected_created

    assert count_auth_sessions(environment) == 2

    with Session(environment.engine) as session:
        created_users = session.scalars(
            select(User).where(
                User.id.not_in(
                    [
                        environment.first.user_id,
                        environment.second.user_id,
                    ]
                )
            )
        ).all()

        assert len(created_users) == expected_created

        assert {user.id for user in created_users} == created_ids

        for user in created_users:
            assert user.is_active is True
            assert user.is_admin is False

            assert user.password_hash != TEST_PASSWORD

            assert verify_password(
                TEST_PASSWORD,
                user.password_hash,
            )

        usernames = [
            user.username
            for user in created_users
        ]

        emails = [
            user.email
            for user in created_users
            if user.email is not None
        ]

        assert len(usernames) == len(set(usernames))
        assert len(emails) == len(set(emails))


@pytest.mark.parametrize(
    ("invalidation", "expected_error"),
    [
        pytest.param(
            "administrator_demoted",
            InvalidActingAdministratorError,
            id="demoted-administrator",
        ),
        pytest.param(
            "administrator_deactivated",
            InvalidActingAdministratorError,
            id="deactivated-administrator",
        ),
        pytest.param(
            "session_revoked",
            InvalidActingAdministratorSessionError,
            id="revoked-session",
        ),
        pytest.param(
            "session_expired",
            InvalidActingAdministratorSessionError,
            id="expired-session",
        ),
    ],
)
def test_stale_administrator_cannot_create_account(
    environment: ConcurrencyEnvironment,
    invalidation: str,
    expected_error: type[Exception],
) -> None:
    """Previously loaded authorization data must not permit creation."""

    worker_ready = Event()
    release_worker = Event()

    def stale_request() -> None:
        with Session(
            environment.engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            administrator = session.get(
                User,
                environment.first.user_id,
            )

            auth_session = session.get(
                AuthSession,
                environment.first.session_id,
            )

            assert administrator is not None
            assert auth_session is not None

            assert administrator.is_admin is True
            assert administrator.is_active is True
            assert auth_session.revoked_at is None

            original_expiry = auth_session.expires_at

            worker_ready.set()

            if not release_worker.wait(timeout=WAIT_TIMEOUT):
                raise TimeoutError(
                    "Stale account creation request was not released."
                )

            # The request still holds its original ORM entities.
            assert administrator.is_admin is True
            assert administrator.is_active is True
            assert auth_session.revoked_at is None
            assert auth_session.expires_at == original_expiry

            with pytest.raises(expected_error):
                apply_creation(
                    session,
                    environment.first,
                    username="unauthorized_user",
                )

            assert session.is_active is True
            assert not session.in_transaction()

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(stale_request)

        try:
            assert worker_ready.wait(timeout=WAIT_TIMEOUT)

            with Session(environment.engine) as session:
                administrator = session.get(
                    User,
                    environment.first.user_id,
                )

                auth_session = session.get(
                    AuthSession,
                    environment.first.session_id,
                )

                assert administrator is not None
                assert auth_session is not None

                if invalidation == "administrator_demoted":
                    administrator.is_admin = False

                elif invalidation == "administrator_deactivated":
                    administrator.is_active = False

                elif invalidation == "session_revoked":
                    auth_session.revoked_at = datetime.now(UTC)

                elif invalidation == "session_expired":
                    auth_session.expires_at = ORIGINAL_TIMESTAMP

                else:
                    raise AssertionError(
                        f"Unknown invalidation: {invalidation}"
                    )

                session.commit()

            release_worker.set()

            future.result(timeout=WAIT_TIMEOUT)

        finally:
            release_worker.set()

    assert count_users(environment) == 2
    assert count_auth_sessions(environment) == 2

    # A rejected request must release its transaction and writer lock.
    created_id = create_account(
        environment,
        environment.second,
        username="authorized_user",
    )

    with Session(environment.engine) as session:
        unauthorized_user = session.scalar(
            select(User).where(
                User.username == "unauthorized_user"
            )
        )

        assert unauthorized_user is None

        authorized_user = session.get(User, created_id)

        assert authorized_user is not None
        assert authorized_user.username == "authorized_user"

    assert count_users(environment) == 3


def test_foreign_administrator_session_cannot_create_account(
    environment: ConcurrencyEnvironment,
) -> None:
    """An administrator cannot authorize creation using another session."""

    with Session(
        environment.engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        with pytest.raises(
            InvalidActingAdministratorSessionError
        ):
            create_admin_user(
                session=session,
                administrator_id=environment.first.user_id,
                auth_session_id=environment.second.session_id,
                data=AdminUserCreateRequest(
                    username="unauthorized_user",
                    password=TEST_PASSWORD,
                ),
            )

        assert session.is_active is True
        assert not session.in_transaction()

    assert count_users(environment) == 2
    assert count_auth_sessions(environment) == 2


def test_commit_failure_rolls_back_created_account(
    environment: ConcurrencyEnvironment,
) -> None:
    """A flushed account must not survive a failed commit."""

    with Session(
        environment.engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:

        def fail_commit() -> None:
            # Account creation has already flushed the new user.
            created_user = session.scalar(
                select(User).where(
                    User.username == "failed_user"
                )
            )

            assert created_user is not None

            # Independent readers must not observe the uncommitted user.
            assert count_users(environment) == 2

            raise RuntimeError("Simulated commit failure")

        with patch.object(
            session,
            "commit",
            side_effect=fail_commit,
        ):
            with pytest.raises(
                RuntimeError,
                match="Simulated commit failure",
            ):
                apply_creation(
                    session,
                    environment.first,
                    username="failed_user",
                )

        assert session.is_active is True
        assert not session.in_transaction()

        assert count_users(environment) == 2
        assert count_auth_sessions(environment) == 2

        # The failed session remains open while another writer proceeds.
        created_id = create_account(
            environment,
            environment.second,
            username="failed_user",
        )

    with Session(environment.engine) as session:
        user = session.get(User, created_id)

        assert user is not None
        assert user.username == "failed_user"

    assert count_users(environment) == 3


def test_hashing_failure_rolls_back_creation_transaction(
    environment: ConcurrencyEnvironment,
) -> None:
    """Password hashing failures must release the writer reservation."""

    with Session(
        environment.engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:

        def fail_hashing(password: str) -> str:
            assert password == TEST_PASSWORD
            assert session.in_transaction()

            raise RuntimeError("Simulated password hashing failure")

        with patch(
            "app.services.user_creation.hash_password",
            side_effect=fail_hashing,
        ):
            with pytest.raises(
                RuntimeError,
                match="Simulated password hashing failure",
            ):
                apply_creation(
                    session,
                    environment.first,
                    username="failed_user",
                )

        assert session.is_active is True
        assert not session.in_transaction()

        assert count_users(environment) == 2
        assert count_auth_sessions(environment) == 2

        created_id = create_account(
            environment,
            environment.second,
            username="failed_user",
        )

    with Session(environment.engine) as session:
        user = session.get(User, created_id)

        assert user is not None

        assert verify_password(
            TEST_PASSWORD,
            user.password_hash,
        )

    assert count_users(environment) == 3


def test_identity_conflict_does_not_prevent_subsequent_creation(
    environment: ConcurrencyEnvironment,
) -> None:
    """A rejected identity must not leave the session unusable."""

    with Session(
        environment.engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        with pytest.raises(AdminUserAlreadyExistsError):
            apply_creation(
                session,
                environment.first,
                username="second_administrator",
            )

        assert session.is_active is True
        assert not session.in_transaction()

        user = apply_creation(
            session,
            environment.first,
            username="valid_user",
        )

        created_id = user.id

        assert not session.in_transaction()

    with Session(environment.engine) as session:
        user = session.get(User, created_id)

        assert user is not None
        assert user.username == "valid_user"

    assert count_users(environment) == 3
    assert count_auth_sessions(environment) == 2


@pytest.mark.parametrize(
    "duplicate_identity",
    [True, False],
    ids=["rejected-creation", "successful-creation"],
)
def test_creation_preserves_acting_authorization_timestamps(
    environment: ConcurrencyEnvironment,
    duplicate_identity: bool,
) -> None:
    """Transactional authorization must not modify acting timestamps."""

    def read_authorization_timestamps() -> tuple[datetime, ...]:
        with Session(environment.engine) as session:
            administrator = session.get(
                User,
                environment.first.user_id,
            )

            auth_session = session.get(
                AuthSession,
                environment.first.session_id,
            )

            assert administrator is not None
            assert auth_session is not None

            return (
                administrator.created_at,
                administrator.updated_at,
                auth_session.created_at,
                auth_session.updated_at,
                auth_session.expires_at,
            )

    original = read_authorization_timestamps()

    if duplicate_identity:
        with pytest.raises(AdminUserAlreadyExistsError):
            create_account(
                environment,
                environment.first,
                username="second_administrator",
            )

        assert count_users(environment) == 2

    else:
        create_account(
            environment,
            environment.first,
            username="new_user",
        )

        assert count_users(environment) == 3

    assert read_authorization_timestamps() == original

    assert count_auth_sessions(environment) == 2