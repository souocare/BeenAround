"""Tests for the administrative overview application service."""

from collections.abc import Generator
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

import pytest
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.db import model_registry  # noqa: F401
from app.db.base import Base
from app.db.diagnostics import DatabaseDiagnostics, DatabaseHealth
from app.db.migration_diagnostics import (
    MigrationDiagnostics,
    MigrationStatus,
)
from app.db.session import create_database_engine
from app.models.instance_settings import InstanceSettings
from app.models.user import User
from app.schemas.admin import AdminOverviewResponse
from app.services.admin_overview import (
    AdminOverviewUnavailableError,
    get_admin_overview,
)

STARTED_AT = datetime(2026, 11, 28, 10, 0, tzinfo=UTC)
DEPLOYMENT_APPLICATION_NAME = "Test BeenAround"
PERSISTED_INSTANCE_NAME = "Our Travel Adventures"


@pytest.fixture
def session(
    tmp_path: Path,
) -> Generator[Session, None, None]:
    """Provide an isolated database with the complete ORM schema."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'admin_overview_service.db'}")

    try:
        Base.metadata.create_all(engine)

        with Session(engine) as db_session:
            db_session.add(
                InstanceSettings(
                    id=1,
                    instance_name=PERSISTED_INSTANCE_NAME,
                    instance_description="A test travel instance.",
                    allow_public_registration=False,
                ),
            )

            db_session.commit()

            yield db_session

    finally:
        engine.dispose()


def collect_overview(
    session: Session,
    *,
    started_at: datetime | None = STARTED_AT,
    started_monotonic: float | None = 100.0,
) -> AdminOverviewResponse:
    """Collect an overview using deterministic application metadata."""

    return get_admin_overview(
        session=session,
        application_name=DEPLOYMENT_APPLICATION_NAME,
        application_version="1.2.3",
        environment="testing",
        started_at=started_at,
        started_monotonic=started_monotonic,
    )


def test_overview_contains_application_metadata(
    session: Session,
) -> None:
    with patch(
        "app.services.admin_overview.monotonic",
        return_value=250.75,
    ):
        overview = collect_overview(session)

    assert overview.application.name == PERSISTED_INSTANCE_NAME
    assert overview.application.version == "1.2.3"
    assert overview.application.environment == "testing"
    assert overview.application.started_at == STARTED_AT
    assert overview.application.uptime_seconds == 150


def test_overview_generated_at_is_utc(
    session: Session,
) -> None:
    before = datetime.now(UTC)

    overview = collect_overview(session)

    assert overview.generated_at.utcoffset() == UTC.utcoffset(overview.generated_at)

    assert before <= overview.generated_at <= datetime.now(UTC)


def test_overview_handles_missing_runtime_metadata(
    session: Session,
) -> None:
    overview = collect_overview(
        session,
        started_at=None,
        started_monotonic=None,
    )

    assert overview.application.started_at is None
    assert overview.application.uptime_seconds is None


def test_overview_uptime_is_never_negative(
    session: Session,
) -> None:
    with patch(
        "app.services.admin_overview.monotonic",
        return_value=99.0,
    ):
        overview = collect_overview(session)

    assert overview.application.uptime_seconds == 0


def test_overview_reports_database_connectivity(
    session: Session,
) -> None:
    overview = collect_overview(session)

    assert overview.health.api == "operational"
    assert overview.health.database == DatabaseHealth.OPERATIONAL
    assert overview.database.engine == "sqlite"
    assert overview.database.size_bytes is not None
    assert overview.database.size_bytes > 0


def test_overview_reports_empty_aggregates(
    session: Session,
) -> None:
    overview = collect_overview(session)

    assert overview.users is not None
    assert overview.sessions is not None
    assert overview.travel_records is not None

    assert overview.users.model_dump() == {
        "registered_count": 0,
        "active_count": 0,
        "inactive_count": 0,
        "admin_count": 0,
        "active_admin_count": 0,
    }

    assert overview.sessions.active_count == 0

    assert overview.travel_records.model_dump() == {
        "country_visits_count": 0,
        "city_visits_count": 0,
        "flights_count": 0,
        "trips_count": 0,
    }


def test_overview_reports_account_aggregates(
    session: Session,
) -> None:
    session.add_all(
        [
            User(
                username="active_admin",
                password_hash="unused",
                is_active=True,
                is_admin=True,
            ),
            User(
                username="active_user",
                password_hash="unused",
                is_active=True,
                is_admin=False,
            ),
            User(
                username="inactive_admin",
                password_hash="unused",
                is_active=False,
                is_admin=True,
            ),
        ]
    )

    session.commit()

    overview = collect_overview(session)

    assert overview.users is not None

    assert overview.users.model_dump() == {
        "registered_count": 3,
        "active_count": 2,
        "inactive_count": 1,
        "admin_count": 2,
        "active_admin_count": 1,
    }


def test_overview_reports_unversioned_database(
    session: Session,
) -> None:
    overview = collect_overview(session)

    assert overview.database.migrations.status == MigrationStatus.UNVERSIONED

    assert overview.database.migrations.current_revisions == []
    assert overview.database.migrations.expected_revisions


def test_overview_preserves_migration_revision_lists(
    session: Session,
) -> None:
    with patch(
        "app.services.admin_overview.get_migration_diagnostics",
        return_value=MigrationDiagnostics(
            status=MigrationStatus.BEHIND,
            current_revisions=("revision_a",),
            expected_revisions=("revision_b", "revision_c"),
        ),
    ):
        overview = collect_overview(session)

    assert overview.database.migrations.status == MigrationStatus.BEHIND
    assert overview.database.migrations.current_revisions == [
        "revision_a",
    ]

    assert overview.database.migrations.expected_revisions == [
        "revision_b",
        "revision_c",
    ]


def test_overview_handles_unavailable_migration_information(
    session: Session,
) -> None:
    with patch(
        "app.services.admin_overview.get_migration_diagnostics",
        return_value=MigrationDiagnostics(
            status=MigrationStatus.UNKNOWN,
            current_revisions=("revision_a",),
            expected_revisions=None,
        ),
    ):
        overview = collect_overview(session)

    assert overview.health.database == DatabaseHealth.OPERATIONAL

    assert overview.database.migrations.status == MigrationStatus.UNKNOWN

    assert overview.database.migrations.current_revisions == [
        "revision_a",
    ]

    assert overview.database.migrations.expected_revisions is None

    assert overview.users is not None
    assert overview.sessions is not None
    assert overview.travel_records is not None


def test_overview_handles_unavailable_database_size(
    session: Session,
) -> None:
    with patch(
        "app.services.admin_overview.get_database_diagnostics",
        return_value=DatabaseDiagnostics(
            engine="sqlite",
            health=DatabaseHealth.OPERATIONAL,
            size_bytes=None,
        ),
    ):
        overview = collect_overview(session)

    assert overview.database.size_bytes is None
    assert overview.health.database == DatabaseHealth.OPERATIONAL

    assert overview.users is not None
    assert overview.sessions is not None
    assert overview.travel_records is not None


def test_overview_handles_unavailable_database(
    session: Session,
) -> None:
    with (
        patch(
            "app.services.admin_overview.get_database_diagnostics",
            return_value=DatabaseDiagnostics(
                engine="sqlite",
                health=DatabaseHealth.UNAVAILABLE,
                size_bytes=None,
            ),
        ),
        patch("app.services.admin_overview.get_user_aggregates") as user_aggregates,
        patch("app.services.admin_overview.AuthSessionRepository") as session_repository,
        patch("app.services.admin_overview.get_travel_record_aggregates") as travel_aggregates,
        patch("app.services.admin_overview.get_migration_diagnostics") as migration_diagnostics,
    ):
        overview = collect_overview(session)

    assert overview.health.api == "operational"
    assert overview.health.database == DatabaseHealth.UNAVAILABLE
    assert overview.database.size_bytes is None

    assert overview.database.migrations.status == MigrationStatus.UNKNOWN

    assert overview.database.migrations.current_revisions is None
    assert overview.database.migrations.expected_revisions is None

    assert overview.users is None
    assert overview.sessions is None
    assert overview.travel_records is None

    user_aggregates.assert_not_called()
    session_repository.assert_not_called()
    travel_aggregates.assert_not_called()
    migration_diagnostics.assert_not_called()


@pytest.mark.parametrize(
    "target",
    [
        "get_user_aggregates",
        "AuthSessionRepository.count_active_sessions",
        "get_travel_record_aggregates",
    ],
)
def test_overview_translates_aggregate_database_failures(
    session: Session,
    target: str,
) -> None:
    with (
        patch(
            f"app.services.admin_overview.{target}",
            side_effect=OperationalError(
                "SELECT internal_details",
                {},
                RuntimeError("Sensitive database information"),
            ),
        ),
        patch("app.services.admin_overview.get_migration_diagnostics") as migration_diagnostics,
        pytest.raises(
            AdminOverviewUnavailableError,
            match="Administrative metrics are temporarily unavailable.",
        ),
    ):
        collect_overview(session)

    migration_diagnostics.assert_not_called()


def test_overview_preserves_unexpected_programming_errors(
    session: Session,
) -> None:
    with (
        patch(
            "app.services.admin_overview.get_user_aggregates",
            side_effect=RuntimeError("Unexpected programming error"),
        ),
        pytest.raises(
            RuntimeError,
            match="Unexpected programming error",
        ),
    ):
        collect_overview(session)


def test_overview_uses_generation_time_for_session_count(
    session: Session,
) -> None:
    with patch(
        "app.services.admin_overview.AuthSessionRepository.count_active_sessions",
        return_value=7,
    ) as count_sessions:
        overview = collect_overview(session)

    count_sessions.assert_called_once_with(
        now=overview.generated_at,
    )

    assert overview.sessions is not None
    assert overview.sessions.active_count == 7


def test_overview_does_not_commit_or_rollback(
    session: Session,
) -> None:
    session.add(
        User(
            username="uncommitted_user",
            password_hash="unused",
        )
    )

    session.flush()

    with (
        patch.object(
            session,
            "commit",
            wraps=session.commit,
        ) as commit,
        patch.object(
            session,
            "rollback",
            wraps=session.rollback,
        ) as rollback,
    ):
        overview = collect_overview(session)

        commit.assert_not_called()
        rollback.assert_not_called()

    assert overview.users is not None
    assert overview.users.registered_count == 1

    session.rollback()

    overview = collect_overview(session)

    assert overview.users is not None
    assert overview.users.registered_count == 0


def test_overview_prefers_persisted_instance_name(
    session: Session,
) -> None:
    overview = collect_overview(session)

    assert overview.application.name == PERSISTED_INSTANCE_NAME
    assert overview.application.name != DEPLOYMENT_APPLICATION_NAME


def test_overview_reflects_updated_instance_name(
    session: Session,
) -> None:
    original = collect_overview(session)

    assert original.application.name == PERSISTED_INSTANCE_NAME

    settings = session.get(InstanceSettings, 1)

    assert settings is not None

    settings.instance_name = "Exploring the World"

    session.commit()

    updated = collect_overview(session)

    assert updated.application.name == "Exploring the World"
    assert original.application.name == PERSISTED_INSTANCE_NAME


def test_overview_reloads_stale_instance_settings(
    session: Session,
) -> None:
    settings = session.get(InstanceSettings, 1)

    assert settings is not None
    assert settings.instance_name == PERSISTED_INSTANCE_NAME

    with Session(session.get_bind()) as writer:
        updated_settings = writer.get(InstanceSettings, 1)

        assert updated_settings is not None

        updated_settings.instance_name = "Updated Travel Instance"

        writer.commit()

    assert settings.instance_name == PERSISTED_INSTANCE_NAME

    overview = collect_overview(session)

    assert overview.application.name == "Updated Travel Instance"


def test_overview_falls_back_when_instance_settings_are_missing(
    session: Session,
) -> None:
    settings = session.get(InstanceSettings, 1)

    assert settings is not None

    session.delete(settings)
    session.commit()

    overview = collect_overview(session)

    assert overview.application.name == DEPLOYMENT_APPLICATION_NAME

    assert overview.health.database == DatabaseHealth.OPERATIONAL

    assert overview.users is not None
    assert overview.sessions is not None
    assert overview.travel_records is not None

    assert session.get(InstanceSettings, 1) is None


def test_overview_falls_back_when_instance_settings_query_fails(
    session: Session,
    caplog: pytest.LogCaptureFixture,
) -> None:
    with patch(
        "app.services.admin_overview.require_instance_settings",
        side_effect=OperationalError(
            "SELECT sensitive internal configuration",
            {},
            Exception("Sensitive database failure"),
        ),
    ):
        overview = collect_overview(session)

    assert overview.application.name == DEPLOYMENT_APPLICATION_NAME
    assert overview.health.database == DatabaseHealth.OPERATIONAL

    assert overview.users is not None
    assert overview.sessions is not None
    assert overview.travel_records is not None

    assert "Could not read the instance name for administrative diagnostics." in caplog.text

    assert "Sensitive database failure" not in caplog.text
    assert "SELECT sensitive internal configuration" not in caplog.text


def test_overview_falls_back_when_instance_settings_table_is_missing(
    session: Session,
) -> None:
    InstanceSettings.__table__.drop(
        bind=session.get_bind(),
    )

    overview = collect_overview(session)

    assert overview.application.name == DEPLOYMENT_APPLICATION_NAME
    assert overview.health.database == DatabaseHealth.OPERATIONAL

    assert overview.users is not None
    assert overview.sessions is not None
    assert overview.travel_records is not None


def test_overview_skips_instance_settings_when_database_is_unavailable(
    session: Session,
) -> None:
    with (
        patch(
            "app.services.admin_overview.get_database_diagnostics",
            return_value=DatabaseDiagnostics(
                engine="sqlite",
                health=DatabaseHealth.UNAVAILABLE,
                size_bytes=None,
            ),
        ),
        patch(
            "app.services.admin_overview.require_instance_settings",
        ) as require_settings,
    ):
        overview = collect_overview(session)

    require_settings.assert_not_called()

    assert overview.application.name == DEPLOYMENT_APPLICATION_NAME
    assert overview.health.database == DatabaseHealth.UNAVAILABLE

    assert overview.users is None
    assert overview.sessions is None
    assert overview.travel_records is None


def test_overview_preserves_unexpected_instance_settings_errors(
    session: Session,
) -> None:
    with (
        patch(
            "app.services.admin_overview.require_instance_settings",
            side_effect=RuntimeError("Unexpected programming error"),
        ),
        pytest.raises(
            RuntimeError,
            match="Unexpected programming error",
        ),
    ):
        collect_overview(session)


def test_overview_does_not_modify_instance_settings(
    session: Session,
) -> None:
    settings = session.get(InstanceSettings, 1)

    assert settings is not None

    original = (
        settings.instance_name,
        settings.instance_description,
        settings.allow_public_registration,
        settings.created_at,
        settings.updated_at,
    )

    collect_overview(session)
    collect_overview(session)

    session.refresh(settings)

    assert (
        settings.instance_name,
        settings.instance_description,
        settings.allow_public_registration,
        settings.created_at,
        settings.updated_at,
    ) == original
