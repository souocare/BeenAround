"""Concurrency and transaction safety tests for public registration."""

from collections.abc import Callable, Generator
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from threading import Barrier, Event
from typing import TypeVar
from uuid import UUID

import pytest
from sqlalchemy import event, select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.core.security import verify_password
from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.schemas.admin import AdminUserCreateRequest
from app.schemas.instance_settings import InstanceSettingsUpdateRequest
from app.schemas.registration import RegistrationRequest
from app.schemas.setup import SetupRequest
from app.services.instance_settings import (
    get_public_info,
    update_settings,
)
from app.services.registration import (
    RegistrationIdentityConflictError,
    RegistrationServiceUnavailableError,
    RegistrationUnavailableError,
    register_user,
)
from app.services.setup import create_initial_admin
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

T = TypeVar("T")
U = TypeVar("U")


class SimulatedTransactionFailure(Exception):
    """Simulate a failure before a transaction commits."""


@dataclass(frozen=True, slots=True)
class AdministratorIdentity:
    """Identify an administrator and their authentication session."""

    user_id: UUID
    session_id: UUID


@dataclass(frozen=True, slots=True)
class AccountSnapshot:
    """Persisted account information independent of an ORM session."""

    id: UUID
    username: str
    email: str | None
    password_hash: str
    is_active: bool
    is_admin: bool


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Provide independent connections to a file-backed SQLite database."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'registration_concurrency.db'}")

    User.__table__.create(engine)
    AuthSession.__table__.create(engine)
    InstanceSettings.__table__.create(engine)

    try:
        yield engine

    finally:
        engine.dispose()


def seed_instance(
    engine: Engine,
    *,
    registration_enabled: bool,
    setup_completed: bool = True,
) -> AdministratorIdentity | None:
    """Initialize the instance for a concurrency scenario."""

    with Session(engine) as session:
        session.add(
            InstanceSettings(
                id=1,
                instance_name="BeenAround",
                allow_public_registration=registration_enabled,
                created_at=ORIGINAL_TIMESTAMP,
                updated_at=ORIGINAL_TIMESTAMP,
            )
        )

        administrator_identity = None

        if setup_completed:
            administrator = User(
                username="administrator",
                email="admin@example.com",
                password_hash="existing-password-hash",
                is_active=True,
                is_admin=True,
            )

            session.add(administrator)
            session.flush()

            auth_session = AuthSession(
                user_id=administrator.id,
                session_type=AuthSessionType.WEB,
                credential_hash="a" * 64,
                expires_at=datetime.now(UTC) + timedelta(days=30),
            )

            session.add(auth_session)
            session.flush()

            administrator_identity = AdministratorIdentity(
                user_id=administrator.id,
                session_id=auth_session.id,
            )

        session.commit()

        return administrator_identity


@pytest.fixture
def administrator(
    database_engine: Engine,
) -> AdministratorIdentity:
    identity = seed_instance(
        database_engine,
        registration_enabled=True,
    )

    assert identity is not None

    return identity


def read_accounts(engine: Engine) -> list[AccountSnapshot]:
    """Read committed accounts using an independent database session."""

    with Session(engine) as session:
        users = session.scalars(select(User).order_by(User.username)).all()

        return [
            AccountSnapshot(
                id=user.id,
                username=user.username,
                email=user.email,
                password_hash=user.password_hash,
                is_active=user.is_active,
                is_admin=user.is_admin,
            )
            for user in users
        ]


def read_registration_policy(engine: Engine) -> bool:
    """Read the committed effective registration policy."""

    with Session(engine) as session:
        return get_public_info(
            session=session,
        ).registration_enabled


def read_auth_session_ids(engine: Engine) -> set[UUID]:
    """Read persisted authentication session identifiers."""

    with Session(engine) as session:
        return set(session.scalars(select(AuthSession.id)).all())


def register_account(
    session: Session,
    *,
    username: str = "public_user",
    email: str | None = "public@example.com",
) -> UUID:
    """Execute the real public registration workflow."""

    response = register_user(
        session=session,
        data=RegistrationRequest(
            username=username,
            email=email,
            password=TEST_PASSWORD,
        ),
    )

    return response.id


def create_administrative_account(
    session: Session,
    administrator: AdministratorIdentity,
    *,
    username: str,
    email: str | None,
) -> UUID:
    """Execute the real administrative creation workflow."""

    user = create_admin_user(
        session=session,
        administrator_id=administrator.user_id,
        auth_session_id=administrator.session_id,
        data=AdminUserCreateRequest(
            username=username,
            email=email,
            password=TEST_PASSWORD,
        ),
    )

    return user.id


def change_registration_policy(
    session: Session,
    administrator: AdministratorIdentity,
    *,
    enabled: bool,
) -> bool:
    """Execute the real administrative settings workflow."""

    response = update_settings(
        session=session,
        administrator_id=administrator.user_id,
        auth_session_id=administrator.session_id,
        data=InstanceSettingsUpdateRequest(
            allow_public_registration=enabled,
        ),
    )

    return response.allow_public_registration


def perform_initial_setup(session: Session) -> UUID:
    """Execute the real first-run setup workflow."""

    user = create_initial_admin(
        session,
        SetupRequest(
            username="initial_admin",
            email="initial@example.com",
            display_name="Initial Administrator",
            password=TEST_PASSWORD,
        ),
    )

    return user.id


def assert_regular_account(account: AccountSnapshot) -> None:
    """Verify the security properties of a newly created account."""

    assert account.is_active is True
    assert account.is_admin is False

    assert account.password_hash.startswith("$argon2id$")
    assert account.password_hash != TEST_PASSWORD

    assert verify_password(
        TEST_PASSWORD,
        account.password_hash,
    )


def run_concurrent_operations(
    engine: Engine,
    first_operation: Callable[[Session], T],
    second_operation: Callable[[Session], U],
) -> tuple[T, U]:
    """Start two independent database operations concurrently."""

    barrier = Barrier(2)

    def execute(operation: Callable[[Session], T]) -> T:
        with Session(
            engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            barrier.wait(timeout=WAIT_TIMEOUT)

            result = operation(session)

            assert session.is_active is True
            assert not session.in_transaction()

            return result

    with ThreadPoolExecutor(max_workers=2) as executor:
        first_future = executor.submit(
            execute,
            first_operation,
        )

        second_future = executor.submit(
            execute,
            second_operation,
        )

        return (
            first_future.result(timeout=WAIT_TIMEOUT),
            second_future.result(timeout=WAIT_TIMEOUT),
        )


def run_ordered_operations(
    engine: Engine,
    first_operation: Callable[[Session], T],
    second_operation: Callable[[Session], U],
    *,
    second_write_prefix: str,
    pause_event: str = "after_flush_postexec",
    while_first_paused: Callable[[], None] | None = None,
    fail_first_commit: bool = False,
) -> tuple[T, U]:
    """Pause the first transaction while a competing writer starts.

    The first operation holds SQLite's write reservation before
    the second operation attempts its initial write statement.

    An optional observer can inspect committed database state while
    the first transaction remains open.

    Failures can be injected before the first transaction commits.
    """

    first_paused = Event()
    second_write_started = Event()
    release_first = Event()

    def pause_first(*args: object) -> None:
        first_paused.set()

        if not release_first.wait(timeout=WAIT_TIMEOUT):
            raise TimeoutError("First transaction was not released.")

    def reject_commit(session: Session) -> None:
        raise SimulatedTransactionFailure("Simulated transaction failure.")

    def observe_second_write(
        connection,
        cursor,
        statement,
        parameters,
        context,
        executemany,
    ) -> None:
        normalized = statement.lstrip().upper()

        if normalized.startswith(second_write_prefix):
            second_write_started.set()

    def execute_first() -> T:
        with Session(
            engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            event.listen(
                session,
                pause_event,
                pause_first,
            )

            if fail_first_commit:
                event.listen(
                    session,
                    "before_commit",
                    reject_commit,
                )

            try:
                result = first_operation(session)

                assert session.is_active is True
                assert not session.in_transaction()

                return result

            finally:
                event.remove(
                    session,
                    pause_event,
                    pause_first,
                )

                if fail_first_commit:
                    event.remove(
                        session,
                        "before_commit",
                        reject_commit,
                    )

    def execute_second() -> U:
        with Session(
            engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            connection = session.connection()

            event.listen(
                connection,
                "before_cursor_execute",
                observe_second_write,
            )

            try:
                result = second_operation(session)

                assert session.is_active is True
                assert not session.in_transaction()

                return result

            finally:
                event.remove(
                    connection,
                    "before_cursor_execute",
                    observe_second_write,
                )

    with ThreadPoolExecutor(max_workers=2) as executor:
        first_future = executor.submit(execute_first)

        try:
            assert first_paused.wait(
                timeout=WAIT_TIMEOUT,
            ), "First transaction did not reach its synchronization point."

            if while_first_paused is not None:
                while_first_paused()

            second_future = executor.submit(execute_second)

            assert second_write_started.wait(
                timeout=WAIT_TIMEOUT,
            ), "Second transaction did not attempt its write."

            assert not second_future.done()

        finally:
            release_first.set()

        return (
            first_future.result(timeout=WAIT_TIMEOUT),
            second_future.result(timeout=WAIT_TIMEOUT),
        )


def attempt_registration(
    session: Session,
    *,
    username: str = "public_user",
    email: str | None = "public@example.com",
) -> UUID | str:
    """Return a successful identity or an expected rejection outcome."""

    try:
        return register_account(
            session,
            username=username,
            email=email,
        )

    except RegistrationIdentityConflictError:
        return "identity-conflict"

    except RegistrationUnavailableError:
        return "registration-unavailable"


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
            "shared_user",
            "first@example.com",
            "shared_user",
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
            "shared_user",
            "shared@example.com",
            "shared_user",
            "shared@example.com",
            1,
            id="duplicate-identity",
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
            "shared_user",
            None,
            " SHARED_USER ",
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
def test_concurrent_public_registrations(
    database_engine: Engine,
    administrator: AdministratorIdentity,
    first_username: str,
    first_email: str | None,
    second_username: str,
    second_email: str | None,
    expected_created: int,
) -> None:
    """Concurrent public requests must preserve identity uniqueness."""

    def first_operation(session: Session) -> UUID | str:
        return attempt_registration(
            session,
            username=first_username,
            email=first_email,
        )

    def second_operation(session: Session) -> UUID | str:
        return attempt_registration(
            session,
            username=second_username,
            email=second_email,
        )

    results = run_concurrent_operations(
        database_engine,
        first_operation,
        second_operation,
    )

    created_ids = {result for result in results if isinstance(result, UUID)}

    assert len(created_ids) == expected_created

    assert results.count("identity-conflict") == 2 - expected_created

    accounts = read_accounts(database_engine)

    assert len(accounts) == 1 + expected_created

    created_accounts = [account for account in accounts if account.id != administrator.user_id]

    assert {account.id for account in created_accounts} == created_ids

    for account in created_accounts:
        assert_regular_account(account)

    usernames = [account.username for account in accounts]

    emails = [account.email for account in accounts if account.email is not None]

    assert len(usernames) == len(set(usernames))
    assert len(emails) == len(set(emails))

    assert read_auth_session_ids(database_engine) == {
        administrator.session_id,
    }


@pytest.mark.parametrize(
    (
        "public_username",
        "public_email",
        "admin_username",
        "admin_email",
        "expected_created",
    ),
    [
        pytest.param(
            "shared_user",
            "public@example.com",
            "shared_user",
            "created@example.com",
            1,
            id="duplicate-username",
        ),
        pytest.param(
            "public_user",
            "shared@example.com",
            "created_user",
            "shared@example.com",
            1,
            id="duplicate-email",
        ),
        pytest.param(
            "public_user",
            "public@example.com",
            "created_user",
            "created@example.com",
            2,
            id="distinct-identities",
        ),
    ],
)
def test_public_and_administrative_creation_are_serialized(
    database_engine: Engine,
    administrator: AdministratorIdentity,
    public_username: str,
    public_email: str,
    admin_username: str,
    admin_email: str,
    expected_created: int,
) -> None:
    """Both creation workflows must preserve shared identity rules."""

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(
            session,
            username=public_username,
            email=public_email,
        )

    def administrative_operation(
        session: Session,
    ) -> UUID | str:
        try:
            return create_administrative_account(
                session,
                administrator,
                username=admin_username,
                email=admin_email,
            )

        except AdminUserAlreadyExistsError:
            return "identity-conflict"

    results = run_concurrent_operations(
        database_engine,
        public_operation,
        administrative_operation,
    )

    created_ids = {result for result in results if isinstance(result, UUID)}

    assert len(created_ids) == expected_created

    assert results.count("identity-conflict") == 2 - expected_created

    accounts = read_accounts(database_engine)

    assert len(accounts) == 1 + expected_created

    created_accounts = [account for account in accounts if account.id != administrator.user_id]

    assert {account.id for account in created_accounts} == created_ids

    for account in created_accounts:
        assert_regular_account(account)

    assert read_auth_session_ids(database_engine) == {
        administrator.session_id,
    }


def test_disabled_registration_does_not_block_admin_creation(
    database_engine: Engine,
) -> None:
    administrator = seed_instance(
        database_engine,
        registration_enabled=False,
    )

    assert administrator is not None

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    def administrative_operation(session: Session) -> UUID:
        return create_administrative_account(
            session,
            administrator,
            username="public_user",
            email="public@example.com",
        )

    public_result, administrative_result = run_concurrent_operations(
        database_engine,
        public_operation,
        administrative_operation,
    )

    assert public_result == "registration-unavailable"
    assert isinstance(administrative_result, UUID)

    accounts = read_accounts(database_engine)

    assert len(accounts) == 2

    created = next(account for account in accounts if account.id == administrative_result)

    assert_regular_account(created)

    assert read_registration_policy(database_engine) is False


@pytest.mark.parametrize(
    ("initial_policy", "new_policy"),
    [
        (True, False),
        (False, True),
    ],
    ids=[
        "disable-before-registration",
        "enable-before-registration",
    ],
)
def test_registration_observes_committed_policy_update(
    database_engine: Engine,
    initial_policy: bool,
    new_policy: bool,
) -> None:
    """A registration must observe the preceding committed policy update."""

    administrator = seed_instance(
        database_engine,
        registration_enabled=initial_policy,
    )

    assert administrator is not None

    def policy_operation(session: Session) -> bool:
        return change_registration_policy(
            session,
            administrator,
            enabled=new_policy,
        )

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    def observe_uncommitted_state() -> None:
        assert read_registration_policy(database_engine) is initial_policy

        assert len(read_accounts(database_engine)) == 1

    policy_result, public_result = run_ordered_operations(
        database_engine,
        policy_operation,
        public_operation,
        second_write_prefix="BEGIN IMMEDIATE",
        while_first_paused=observe_uncommitted_state,
    )

    assert policy_result is new_policy

    assert read_registration_policy(database_engine) is new_policy

    accounts = read_accounts(database_engine)

    if new_policy:
        assert isinstance(public_result, UUID)
        assert len(accounts) == 2

        created = next(account for account in accounts if account.id == public_result)

        assert_regular_account(created)

    else:
        assert public_result == "registration-unavailable"
        assert len(accounts) == 1

    assert read_auth_session_ids(database_engine) == {
        administrator.session_id,
    }


def test_registration_can_commit_before_policy_is_disabled(
    database_engine: Engine,
    administrator: AdministratorIdentity,
) -> None:
    """A registration authorized first may finish before disabling."""

    def public_operation(session: Session) -> UUID:
        return register_account(session)

    def policy_operation(session: Session) -> bool:
        return change_registration_policy(
            session,
            administrator,
            enabled=False,
        )

    def observe_uncommitted_state() -> None:
        assert len(read_accounts(database_engine)) == 1

        assert read_registration_policy(database_engine) is True

    public_result, policy_result = run_ordered_operations(
        database_engine,
        public_operation,
        policy_operation,
        second_write_prefix="UPDATE AUTH_SESSIONS",
        while_first_paused=observe_uncommitted_state,
    )

    assert isinstance(public_result, UUID)
    assert policy_result is False

    accounts = read_accounts(database_engine)

    assert len(accounts) == 2

    created = next(account for account in accounts if account.id == public_result)

    assert_regular_account(created)

    assert read_registration_policy(database_engine) is False

    with Session(database_engine) as session:
        with pytest.raises(RegistrationUnavailableError):
            register_account(
                session,
                username="later_user",
                email="later@example.com",
            )

    assert len(read_accounts(database_engine)) == 2


def test_registration_rejected_before_policy_is_enabled(
    database_engine: Engine,
) -> None:
    """A later policy change must not authorize an earlier rejection."""

    administrator = seed_instance(
        database_engine,
        registration_enabled=False,
    )

    assert administrator is not None

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    def policy_operation(session: Session) -> bool:
        return change_registration_policy(
            session,
            administrator,
            enabled=True,
        )

    # Rejected registration never flushes a new account. Pause after
    # acquiring BEGIN IMMEDIATE instead of waiting for a flush event.
    first_reserved = Event()
    second_write_started = Event()
    release_first = Event()

    def pause_registration(
        connection,
        cursor,
        statement,
        parameters,
        context,
        executemany,
    ) -> None:
        if statement.strip().upper() != "BEGIN IMMEDIATE":
            return

        first_reserved.set()

        if not release_first.wait(timeout=WAIT_TIMEOUT):
            raise TimeoutError("Registration transaction was not released.")

    def observe_policy_write(
        connection,
        cursor,
        statement,
        parameters,
        context,
        executemany,
    ) -> None:
        if statement.lstrip().upper().startswith("UPDATE AUTH_SESSIONS"):
            second_write_started.set()

    def public_worker() -> UUID | str:
        with Session(
            database_engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            connection = session.connection()

            event.listen(
                connection,
                "after_cursor_execute",
                pause_registration,
            )

            try:
                result = public_operation(session)

                assert not session.in_transaction()

                return result

            finally:
                event.remove(
                    connection,
                    "after_cursor_execute",
                    pause_registration,
                )

    def policy_worker() -> bool:
        with Session(
            database_engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            connection = session.connection()

            event.listen(
                connection,
                "before_cursor_execute",
                observe_policy_write,
            )

            try:
                return policy_operation(session)

            finally:
                event.remove(
                    connection,
                    "before_cursor_execute",
                    observe_policy_write,
                )

    with ThreadPoolExecutor(max_workers=2) as executor:
        public_future = executor.submit(public_worker)

        try:
            assert first_reserved.wait(timeout=WAIT_TIMEOUT)

            policy_future = executor.submit(policy_worker)

            assert second_write_started.wait(timeout=WAIT_TIMEOUT)

            assert not policy_future.done()

        finally:
            release_first.set()

        assert public_future.result(timeout=WAIT_TIMEOUT) == "registration-unavailable"

        assert policy_future.result(timeout=WAIT_TIMEOUT) is True

    assert len(read_accounts(database_engine)) == 1

    assert read_registration_policy(database_engine) is True

    with Session(database_engine) as session:
        created_id = register_account(session)

    assert isinstance(created_id, UUID)

    assert len(read_accounts(database_engine)) == 2


@pytest.mark.parametrize(
    ("initial_policy", "attempted_policy"),
    [
        (True, False),
        (False, True),
    ],
    ids=[
        "failed-disable",
        "failed-enable",
    ],
)
def test_registration_ignores_rolled_back_policy_update(
    database_engine: Engine,
    initial_policy: bool,
    attempted_policy: bool,
) -> None:
    """Uncommitted policy changes must never authorize registration."""

    administrator = seed_instance(
        database_engine,
        registration_enabled=initial_policy,
    )

    assert administrator is not None

    def policy_operation(session: Session) -> str:
        with pytest.raises(SimulatedTransactionFailure):
            change_registration_policy(
                session,
                administrator,
                enabled=attempted_policy,
            )

        return "rolled-back"

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    def observe_uncommitted_state() -> None:
        assert read_registration_policy(database_engine) is initial_policy

    policy_result, public_result = run_ordered_operations(
        database_engine,
        policy_operation,
        public_operation,
        second_write_prefix="BEGIN IMMEDIATE",
        while_first_paused=observe_uncommitted_state,
        fail_first_commit=True,
    )

    assert policy_result == "rolled-back"

    assert read_registration_policy(database_engine) is initial_policy

    accounts = read_accounts(database_engine)

    if initial_policy:
        assert isinstance(public_result, UUID)
        assert len(accounts) == 2

        created = next(account for account in accounts if account.id == public_result)

        assert_regular_account(created)

    else:
        assert public_result == "registration-unavailable"
        assert len(accounts) == 1

    assert read_auth_session_ids(database_engine) == {
        administrator.session_id,
    }


def test_public_registration_cannot_win_initial_setup_race(
    database_engine: Engine,
) -> None:
    """Public registration must never become the initial account."""

    seed_instance(
        database_engine,
        registration_enabled=True,
        setup_completed=False,
    )

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    public_result, setup_result = run_concurrent_operations(
        database_engine,
        public_operation,
        perform_initial_setup,
    )

    accounts = read_accounts(database_engine)

    initial_admin = next(account for account in accounts if account.id == setup_result)

    assert initial_admin.username == "initial_admin"
    assert initial_admin.is_active is True
    assert initial_admin.is_admin is True

    assert len([account for account in accounts if account.is_admin]) == 1

    if isinstance(public_result, UUID):
        assert len(accounts) == 2

        registered_account = next(account for account in accounts if account.id == public_result)

        assert_regular_account(registered_account)

    else:
        assert public_result == "registration-unavailable"
        assert len(accounts) == 1

    assert read_auth_session_ids(database_engine) == set()


def test_registration_observes_committed_initial_setup(
    database_engine: Engine,
) -> None:
    """Registration may proceed after the initial administrator commits."""

    seed_instance(
        database_engine,
        registration_enabled=True,
        setup_completed=False,
    )

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    def observe_uncommitted_setup() -> None:
        assert read_accounts(database_engine) == []

        assert read_registration_policy(database_engine) is False

    setup_result, public_result = run_ordered_operations(
        database_engine,
        perform_initial_setup,
        public_operation,
        second_write_prefix="BEGIN IMMEDIATE",
        while_first_paused=observe_uncommitted_setup,
    )

    assert isinstance(setup_result, UUID)
    assert isinstance(public_result, UUID)

    accounts = read_accounts(database_engine)

    assert len(accounts) == 2

    initial_admin = next(account for account in accounts if account.id == setup_result)

    registered_account = next(account for account in accounts if account.id == public_result)

    assert initial_admin.is_active is True
    assert initial_admin.is_admin is True

    assert_regular_account(registered_account)

    assert read_registration_policy(database_engine) is True

    assert read_auth_session_ids(database_engine) == set()


def test_registration_rejects_rolled_back_initial_setup(
    database_engine: Engine,
) -> None:
    """A failed initial setup must not enable public registration."""

    seed_instance(
        database_engine,
        registration_enabled=True,
        setup_completed=False,
    )

    def failing_setup(session: Session) -> str:
        with pytest.raises(SimulatedTransactionFailure):
            perform_initial_setup(session)

        return "rolled-back"

    def public_operation(session: Session) -> UUID | str:
        return attempt_registration(session)

    setup_result, public_result = run_ordered_operations(
        database_engine,
        failing_setup,
        public_operation,
        second_write_prefix="BEGIN IMMEDIATE",
        fail_first_commit=True,
    )

    assert setup_result == "rolled-back"
    assert public_result == "registration-unavailable"

    assert read_accounts(database_engine) == []

    assert read_registration_policy(database_engine) is False

    assert read_auth_session_ids(database_engine) == set()

    # A new setup attempt must still be able to initialize the instance.
    with Session(
        database_engine,
        expire_on_commit=False,
    ) as session:
        administrator_id = perform_initial_setup(session)

    accounts = read_accounts(database_engine)

    assert len(accounts) == 1
    assert accounts[0].id == administrator_id
    assert accounts[0].is_admin is True

    assert read_registration_policy(database_engine) is True


def test_concurrent_registration_can_reuse_rolled_back_identity(
    database_engine: Engine,
    administrator: AdministratorIdentity,
) -> None:
    """A failed registration must not reserve an identity permanently."""

    def failing_registration(session: Session) -> str:
        with pytest.raises(SimulatedTransactionFailure):
            register_account(session)

        return "rolled-back"

    def successful_registration(session: Session) -> UUID | str:
        return attempt_registration(session)

    def observe_uncommitted_account() -> None:
        accounts = read_accounts(database_engine)

        assert len(accounts) == 1
        assert accounts[0].id == administrator.user_id

    first_result, second_result = run_ordered_operations(
        database_engine,
        failing_registration,
        successful_registration,
        second_write_prefix="BEGIN IMMEDIATE",
        while_first_paused=observe_uncommitted_account,
        fail_first_commit=True,
    )

    assert first_result == "rolled-back"
    assert isinstance(second_result, UUID)

    accounts = read_accounts(database_engine)

    assert len(accounts) == 2

    created = next(account for account in accounts if account.id == second_result)

    assert created.username == "public_user"
    assert created.email == "public@example.com"

    assert_regular_account(created)

    assert read_auth_session_ids(database_engine) == {
        administrator.session_id,
    }


def test_registration_handles_real_sqlite_writer_contention(
    database_engine: Engine,
    administrator: AdministratorIdentity,
) -> None:
    """A real SQLite lock failure must leave registration recoverable."""

    with (
        database_engine.connect() as blocking_connection,
        database_engine.connect() as registration_connection,
    ):
        original_timeout = registration_connection.exec_driver_sql(
            "PRAGMA busy_timeout"
        ).scalar_one()

        registration_connection.exec_driver_sql("PRAGMA busy_timeout=0")

        registration_connection.commit()

        blocking_connection.exec_driver_sql("BEGIN IMMEDIATE")

        try:
            with Session(
                bind=registration_connection,
                autoflush=False,
                expire_on_commit=False,
            ) as session:
                with pytest.raises(RegistrationServiceUnavailableError):
                    register_account(session)

                assert session.is_active is True
                assert not session.in_transaction()

            accounts = read_accounts(database_engine)

            assert len(accounts) == 1
            assert accounts[0].id == administrator.user_id

        finally:
            blocking_connection.rollback()
            registration_connection.rollback()

            registration_connection.exec_driver_sql(f"PRAGMA busy_timeout={int(original_timeout)}")

            registration_connection.commit()

    with Session(
        database_engine,
        expire_on_commit=False,
    ) as session:
        created_id = register_account(session)

    accounts = read_accounts(database_engine)

    assert len(accounts) == 2

    created = next(account for account in accounts if account.id == created_id)

    assert_regular_account(created)
