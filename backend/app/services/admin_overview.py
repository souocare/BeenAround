"""Application service for instance-wide administrative diagnostics."""

import logging
from datetime import UTC, datetime
from time import monotonic

from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import Session

from app.db.diagnostics import (
    DatabaseHealth,
    get_database_diagnostics,
)
from app.db.migration_diagnostics import (
    MigrationStatus,
    get_migration_diagnostics,
)
from app.repositories.admin_overview import (
    get_travel_record_aggregates,
    get_user_aggregates,
)
from app.repositories.auth_sessions import AuthSessionRepository
from app.schemas.admin import (
    AdminApplicationOverviewResponse,
    AdminDatabaseOverviewResponse,
    AdminHealthOverviewResponse,
    AdminMigrationOverviewResponse,
    AdminOverviewResponse,
    AdminSessionsOverviewResponse,
    AdminTravelRecordsOverviewResponse,
    AdminUsersOverviewResponse,
)
from app.services.instance_settings import (
    InstanceSettingsUnavailableError,
    require_instance_settings,
)

logger = logging.getLogger(__name__)


class AdminOverviewUnavailableError(Exception):
    """Required administrative metrics could not be collected."""


def _get_uptime_seconds(
    started_monotonic: float | None,
) -> int | None:
    """Calculate process uptime independently of wall-clock changes."""

    if started_monotonic is None:
        return None

    return max(0, int(monotonic() - started_monotonic))


def _resolve_instance_name(
    *,
    session: Session,
    fallback_name: str,
) -> str:
    """Resolve the persisted instance name for administrative diagnostics.

    Missing or unreadable instance settings must not prevent otherwise
    available administrative diagnostics from being returned.

    The deployment application name is used only as a diagnostic fallback.

    The caller owns the database transaction.
    """

    try:
        return require_instance_settings(session).instance_name

    except InstanceSettingsUnavailableError:
        return fallback_name

    except DBAPIError:
        logger.warning("Could not read the instance name for administrative diagnostics.")

        return fallback_name


def get_admin_overview(
    *,
    session: Session,
    application_name: str,
    application_version: str,
    environment: str,
    started_at: datetime | None,
    started_monotonic: float | None,
) -> AdminOverviewResponse:
    """Collect non-sensitive instance diagnostics and aggregate metrics.

    The caller owns the database transaction.

    The persisted instance name takes precedence over the deployment
    application name whenever the instance configuration is available.

    Unavailable database connectivity produces a partial overview.
    Failed aggregate queries prevent a complete overview from being
    returned and are translated into an application-level error.
    """

    generated_at = datetime.now(UTC)

    database = get_database_diagnostics(session)

    instance_name = application_name

    health = AdminHealthOverviewResponse(
        api="operational",
        database=database.health,
    )

    migrations = AdminMigrationOverviewResponse(
        status=MigrationStatus.UNKNOWN,
        current_revisions=None,
        expected_revisions=None,
    )

    users = None
    sessions = None
    travel_records = None

    if database.health == DatabaseHealth.OPERATIONAL:
        try:
            users = AdminUsersOverviewResponse.model_validate(get_user_aggregates(session))

            sessions = AdminSessionsOverviewResponse(
                active_count=AuthSessionRepository(session).count_active_sessions(
                    now=generated_at,
                ),
            )

            travel_records = AdminTravelRecordsOverviewResponse.model_validate(
                get_travel_record_aggregates(session)
            )

        except DBAPIError as error:
            logger.warning("Could not collect administrative database aggregates.")

            raise AdminOverviewUnavailableError(
                "Administrative metrics are temporarily unavailable."
            ) from error

        migration_diagnostics = get_migration_diagnostics(session)

        migrations = AdminMigrationOverviewResponse(
            status=migration_diagnostics.status,
            current_revisions=(
                list(migration_diagnostics.current_revisions)
                if migration_diagnostics.current_revisions is not None
                else None
            ),
            expected_revisions=(
                list(migration_diagnostics.expected_revisions)
                if migration_diagnostics.expected_revisions is not None
                else None
            ),
        )

        instance_name = _resolve_instance_name(
            session=session,
            fallback_name=application_name,
        )

    application = AdminApplicationOverviewResponse(
        name=instance_name,
        version=application_version,
        environment=environment,
        started_at=started_at,
        uptime_seconds=_get_uptime_seconds(started_monotonic),
    )

    return AdminOverviewResponse(
        generated_at=generated_at,
        application=application,
        health=health,
        database=AdminDatabaseOverviewResponse(
            engine=database.engine,
            size_bytes=database.size_bytes,
            migrations=migrations,
        ),
        users=users,
        sessions=sessions,
        travel_records=travel_records,
    )
