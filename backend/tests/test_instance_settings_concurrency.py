"""Concurrency and transaction safety tests for instance settings."""

from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from pathlib import Path
from threading import Event
from uuid import UUID

import pytest
from sqlalchemy import event, text
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session

from app.db.session import create_database_engine
from app.models.auth_session import AuthSession, AuthSessionType
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.repositories.instance_settings import InstanceSettingsRepository
from app.schemas.instance_settings import (
    InstanceSettingsResponse,
    InstanceSettingsUpdateRequest,
)
from app.services.admin_authorization import (
    InvalidActingAdministratorError,
    InvalidActingAdministratorSessionError,
)
from app.services.instance_settings import (
    InstanceSettingsUnavailableError,
    get_public_info,
    get_settings,
    update_settings,
)


ORIGINAL_TIMESTAMP = datetime(
    2020,
    1,
    1,
    12,
    0,
    tzinfo=UTC,
)

WAIT_TIMEOUT = 15


@dataclass(frozen=True, slots=True)
class AdministratorIdentity:
    """Identify an administrator and their authentication session."""

    user_id: UUID
    session_id: UUID


@dataclass(frozen=True, slots=True)
class ConcurrencyEnvironment:
    """Independent administrators sharing one instance configuration."""

    engine: Engine
    first: AdministratorIdentity
    second: AdministratorIdentity


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Provide independent connections to a file-backed SQLite database."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'instance_settings_concurrency.db'}"
    )

    User.__table__.create(engine)
    AuthSession.__table__.create(engine)
    InstanceSettings.__table__.create(engine)

    try:
        yield engine

    finally:
        engine.dispose()


@pytest.fixture
def environment(
    database_engine: Engine,
) -> ConcurrencyEnvironment:
    """Create two administrators and the instance settings singleton."""

    with Session(database_engine) as session:
        first_user = User(
            username="first_administrator",
            password_hash="test-password-hash",
            is_active=True,
            is_admin=True,
        )

        second_user = User(
            username="second_administrator",
            password_hash="test-password-hash",
            is_active=True,
            is_admin=True,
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
        )

        second_session = AuthSession(
            user_id=second_user.id,
            session_type=AuthSessionType.MOBILE,
            credential_hash="b" * 64,
            expires_at=expires_at,
        )

        settings = InstanceSettings(
            id=1,
            instance_name="BeenAround",
            instance_description=None,
            allow_public_registration=False,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        session.add_all(
            [
                first_session,
                second_session,
                settings,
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


def apply_patch(
    session: Session,
    administrator: AdministratorIdentity,
    **changes,
) -> InstanceSettingsResponse:
    """Apply a settings update using an existing database session."""

    return update_settings(
        session=session,
        administrator_id=administrator.user_id,
        auth_session_id=administrator.session_id,
        data=InstanceSettingsUpdateRequest(**changes),
    )


def write_settings(
    environment: ConcurrencyEnvironment,
    administrator: AdministratorIdentity,
    **changes,
) -> InstanceSettingsResponse:
    """Apply a settings update using an independent database session."""

    with Session(
        environment.engine,
        autoflush=False,
        expire_on_commit=False,
    ) as session:
        return apply_patch(
            session,
            administrator,
            **changes,
        )


def read_settings(
    environment: ConcurrencyEnvironment,
) -> InstanceSettingsResponse:
    """Read persisted settings using an independent database session."""

    with Session(environment.engine) as session:
        return get_settings(session=session)


@pytest.mark.parametrize(
    ("first_changes", "second_changes", "expected"),
    [
        (
            {"instance_name": "First administrator name"},
            {"instance_description": "Second administrator description"},
            {
                "instance_name": "First administrator name",
                "instance_description": "Second administrator description",
                "allow_public_registration": False,
            },
        ),
        (
            {"instance_name": "First name"},
            {"instance_name": "Second name"},
            {
                "instance_name": "Second name",
                "instance_description": None,
                "allow_public_registration": False,
            },
        ),
        (
            {"instance_name": "Updated name"},
            {},
            {
                "instance_name": "Updated name",
                "instance_description": None,
                "allow_public_registration": False,
            },
        ),
        (
            {"instance_name": "Updated name"},
            {"instance_description": None},
            {
                "instance_name": "Updated name",
                "instance_description": None,
                "allow_public_registration": False,
            },
        ),
        (
            {"allow_public_registration": True},
            {"instance_name": "Updated name"},
            {
                "instance_name": "Updated name",
                "instance_description": None,
                "allow_public_registration": True,
            },
        ),
        (
            {"instance_description": "Updated description"},
            {"allow_public_registration": True},
            {
                "instance_name": "BeenAround",
                "instance_description": "Updated description",
                "allow_public_registration": True,
            },
        ),
    ],
    ids=[
        "different-fields",
        "same-field",
        "empty-patch",
        "idempotent-patch",
        "preserve-registration-policy",
        "preserve-description",
    ],
)
def test_stale_concurrent_settings_update(
    environment: ConcurrencyEnvironment,
    first_changes,
    second_changes,
    expected,
) -> None:
    """A stale settings entity must not overwrite committed changes."""

    worker_ready = Event()
    release_worker = Event()

    def competing_update() -> InstanceSettingsResponse:
        with Session(
            environment.engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            administrator = session.get(
                User,
                environment.second.user_id,
            )

            auth_session = session.get(
                AuthSession,
                environment.second.session_id,
            )

            cached_settings = InstanceSettingsRepository(
                session,
            ).get_settings()

            assert administrator is not None
            assert auth_session is not None
            assert cached_settings is not None

            assert cached_settings.instance_name == "BeenAround"
            assert cached_settings.instance_description is None
            assert cached_settings.allow_public_registration is False

            worker_ready.set()

            if not release_worker.wait(timeout=WAIT_TIMEOUT):
                raise TimeoutError(
                    "Competing settings request was not released."
                )

            # The ORM entity still contains its previously loaded values.
            assert cached_settings.instance_name == "BeenAround"
            assert cached_settings.instance_description is None
            assert cached_settings.allow_public_registration is False

            return apply_patch(
                session,
                environment.second,
                **second_changes,
            )

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(competing_update)

        try:
            assert worker_ready.wait(timeout=WAIT_TIMEOUT)

            first_response = write_settings(
                environment,
                environment.first,
                **first_changes,
            )

            release_worker.set()

            second_response = future.result(
                timeout=WAIT_TIMEOUT,
            )

        finally:
            release_worker.set()

    persisted = read_settings(environment)

    assert persisted.model_dump(
        exclude={"created_at", "updated_at"},
    ) == expected

    assert second_response == persisted

    assert persisted.created_at == ORIGINAL_TIMESTAMP

    if second_changes in ({}, {"instance_description": None}):
        assert second_response.updated_at == first_response.updated_at


def test_concurrent_writers_are_serialized(
    environment: ConcurrencyEnvironment,
) -> None:
    """A competing writer must preserve changes committed by the first."""

    first_update_flushed = Event()
    second_write_started = Event()
    release_first_writer = Event()

    def pause_first_writer(
        session: Session,
        flush_context,
    ) -> None:
        first_update_flushed.set()

        if not release_first_writer.wait(timeout=WAIT_TIMEOUT):
            raise TimeoutError(
                "First settings writer was not released."
            )

    def observe_second_write(
        connection,
        cursor,
        statement,
        parameters,
        context,
        executemany,
    ) -> None:
        normalized = statement.lstrip().upper()

        if normalized.startswith("UPDATE AUTH_SESSIONS"):
            second_write_started.set()

    def first_writer() -> InstanceSettingsResponse:
        with Session(
            environment.engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            event.listen(
                session,
                "after_flush_postexec",
                pause_first_writer,
            )

            return apply_patch(
                session,
                environment.first,
                instance_name="First writer name",
            )

    def second_writer() -> InstanceSettingsResponse:
        with Session(
            environment.engine,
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
                return apply_patch(
                    session,
                    environment.second,
                    instance_description="Second writer description",
                )

            finally:
                event.remove(
                    connection,
                    "before_cursor_execute",
                    observe_second_write,
                )

    with ThreadPoolExecutor(max_workers=2) as executor:
        first_future = executor.submit(first_writer)

        try:
            assert first_update_flushed.wait(
                timeout=WAIT_TIMEOUT,
            )

            second_future = executor.submit(second_writer)

            assert second_write_started.wait(
                timeout=WAIT_TIMEOUT,
            )

            # The first writer still holds SQLite's write reservation.
            assert not second_future.done()

        finally:
            release_first_writer.set()

        first_response = first_future.result(
            timeout=WAIT_TIMEOUT,
        )

        second_response = second_future.result(
            timeout=WAIT_TIMEOUT,
        )

    assert first_response.instance_name == "First writer name"
    assert first_response.instance_description is None

    assert second_response.instance_name == "First writer name"

    assert (
        second_response.instance_description
        == "Second writer description"
    )

    assert read_settings(environment) == second_response


def test_readers_do_not_observe_uncommitted_settings(
    environment: ConcurrencyEnvironment,
) -> None:
    """Public and administrative reads must not expose uncommitted changes."""

    update_flushed = Event()
    release_writer = Event()

    def pause_writer(
        session: Session,
        flush_context,
    ) -> None:
        update_flushed.set()

        if not release_writer.wait(timeout=WAIT_TIMEOUT):
            raise TimeoutError(
                "Settings writer was not released."
            )

    def writer() -> InstanceSettingsResponse:
        with Session(
            environment.engine,
            autoflush=False,
            expire_on_commit=False,
        ) as session:
            event.listen(
                session,
                "after_flush_postexec",
                pause_writer,
            )

            return apply_patch(
                session,
                environment.first,
                instance_name="Uncommitted name",
                allow_public_registration=True,
            )

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(writer)

        try:
            assert update_flushed.wait(
                timeout=WAIT_TIMEOUT,
            )

            administrative = read_settings(environment)

            assert administrative.instance_name == "BeenAround"

            assert administrative.allow_public_registration is False

            with Session(environment.engine) as session:
                public = get_public_info(session=session)

                assert public.instance_name == "BeenAround"
                assert public.registration_enabled is False

        finally:
            release_writer.set()

        response = future.result(
            timeout=WAIT_TIMEOUT,
        )

    assert response.instance_name == "Uncommitted name"
    assert response.allow_public_registration is True

    assert read_settings(environment) == response

    with Session(environment.engine) as session:
        public = get_public_info(session=session)

        assert public.instance_name == "Uncommitted name"
        assert public.registration_enabled is True


@pytest.mark.parametrize(
    ("invalidation", "expected_error"),
    [
        (
            "administrator_demoted",
            InvalidActingAdministratorError,
        ),
        (
            "administrator_deactivated",
            InvalidActingAdministratorError,
        ),
        (
            "session_revoked",
            InvalidActingAdministratorSessionError,
        ),
        (
            "session_expired",
            InvalidActingAdministratorSessionError,
        ),
    ],
)
def test_stale_request_cannot_update_after_losing_authorization(
    environment: ConcurrencyEnvironment,
    invalidation,
    expected_error,
) -> None:
    """Authorization must be revalidated after authentication dependencies."""

    original = read_settings(environment)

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

            worker_ready.set()

            if not release_worker.wait(timeout=WAIT_TIMEOUT):
                raise TimeoutError(
                    "Stale administrative request was not released."
                )

            # The request still holds its previously loaded ORM entities.
            assert administrator.is_admin is True
            assert administrator.is_active is True
            assert auth_session.revoked_at is None

            apply_patch(
                session,
                environment.first,
                instance_name="Unauthorized name",
                allow_public_registration=True,
            )

    with ThreadPoolExecutor(max_workers=1) as executor:
        future = executor.submit(stale_request)

        try:
            assert worker_ready.wait(
                timeout=WAIT_TIMEOUT,
            )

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

            with pytest.raises(expected_error):
                future.result(timeout=WAIT_TIMEOUT)

        finally:
            release_worker.set()

    assert read_settings(environment) == original

    # A rejected request must release its transaction and writer lock.
    response = write_settings(
        environment,
        environment.second,
        instance_name="Authorized name",
    )

    assert response.instance_name == "Authorized name"


def test_foreign_administrator_session_cannot_update_settings(
    environment: ConcurrencyEnvironment,
) -> None:
    """An administrator cannot authorize writes using another user's session."""

    original = read_settings(environment)

    with Session(environment.engine) as session:
        with pytest.raises(
            InvalidActingAdministratorSessionError,
        ):
            update_settings(
                session=session,
                administrator_id=environment.first.user_id,
                auth_session_id=environment.second.session_id,
                data=InstanceSettingsUpdateRequest(
                    instance_name="Unauthorized name",
                    allow_public_registration=True,
                ),
            )

        assert not session.in_transaction()

    assert read_settings(environment) == original


def test_database_update_failure_rolls_back_settings(
    environment: ConcurrencyEnvironment,
) -> None:
    """A real database constraint failure must not persist partial settings."""

    original = read_settings(environment)

    with environment.engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_instance_settings_update
                BEFORE UPDATE ON instance_settings
                WHEN NEW.instance_name = 'Rejected name'
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'Instance settings update rejected by test'
                    );
                END
                """
            )
        )

    try:
        with Session(environment.engine) as session:
            with pytest.raises(
                InstanceSettingsUnavailableError,
            ):
                apply_patch(
                    session,
                    environment.first,
                    instance_name="Rejected name",
                    instance_description="Rejected description",
                    allow_public_registration=True,
                )

            assert not session.in_transaction()

        assert read_settings(environment) == original

    finally:
        with environment.engine.begin() as connection:
            connection.execute(
                text(
                    "DROP TRIGGER IF EXISTS "
                    "reject_instance_settings_update"
                )
            )


def test_successful_update_after_failed_transaction(
    environment: ConcurrencyEnvironment,
) -> None:
    """A failed settings transaction must release SQLite's writer lock."""

    original = read_settings(environment)

    with environment.engine.begin() as connection:
        connection.execute(
            text(
                """
                CREATE TRIGGER reject_registration_enable
                BEFORE UPDATE ON instance_settings
                WHEN NEW.allow_public_registration = 1
                BEGIN
                    SELECT RAISE(
                        ABORT,
                        'Registration update rejected by test'
                    );
                END
                """
            )
        )

    try:
        with Session(environment.engine) as failed_session:
            with pytest.raises(
                InstanceSettingsUnavailableError,
            ):
                apply_patch(
                    failed_session,
                    environment.first,
                    instance_name="Rejected name",
                    allow_public_registration=True,
                )

            assert not failed_session.in_transaction()

            # Keep the failed session open while another request writes.
            # The rollback, not session closure, must release the lock.
            response = write_settings(
                environment,
                environment.second,
                instance_name="Successful name",
            )

            assert response.instance_name == "Successful name"
            assert response.instance_description is None
            assert response.allow_public_registration is False

            assert response.created_at == original.created_at

            assert read_settings(environment) == response

    finally:
        with environment.engine.begin() as connection:
            connection.execute(
                text(
                    "DROP TRIGGER IF EXISTS "
                    "reject_registration_enable"
                )
            )