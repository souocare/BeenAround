"""Application services for persistent instance-wide settings."""

import logging
from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import Session

from app.core.version import API_VERSION, get_application_version
from app.models.instance_settings import InstanceSettings
from app.repositories.instance_settings import InstanceSettingsRepository
from app.schemas.instance_settings import (
    InstanceSettingsResponse,
    InstanceSettingsUpdateRequest,
    PublicInstanceInfoResponse,
)
from app.services.admin_authorization import authorize_admin_mutation
from app.services.auth_sessions import normalize_datetime
from app.services.registration_policy import is_public_registration_enabled

logger = logging.getLogger(__name__)


class InstanceSettingsUnavailableError(Exception):
    """The persistent instance configuration is unavailable."""


def require_instance_settings(
    session: Session,
) -> InstanceSettings:
    """Load the required singleton without creating default settings."""

    settings = InstanceSettingsRepository(session).get_settings()

    if settings is None:
        logger.warning("Persistent instance settings are missing.")

        raise InstanceSettingsUnavailableError("Instance settings are temporarily unavailable.")

    return settings


def _build_settings_response(
    settings: InstanceSettings,
) -> InstanceSettingsResponse:
    """Build an administrative snapshot with UTC timestamps."""

    return InstanceSettingsResponse(
        instance_name=settings.instance_name,
        instance_description=settings.instance_description,
        allow_public_registration=settings.allow_public_registration,
        created_at=normalize_datetime(settings.created_at),
        updated_at=normalize_datetime(settings.updated_at),
    )


def get_settings(
    *,
    session: Session,
) -> InstanceSettingsResponse:
    """Return persistent administrative settings without modifying them.

    The caller is responsible for read authorization and transaction
    ownership.
    """

    try:
        settings = require_instance_settings(session)

        return _build_settings_response(settings)

    except DBAPIError as error:
        logger.warning("Could not read persistent instance settings.")

        raise InstanceSettingsUnavailableError(
            "Instance settings are temporarily unavailable."
        ) from error


def update_settings(
    *,
    session: Session,
    administrator_id: UUID,
    auth_session_id: UUID,
    data: InstanceSettingsUpdateRequest,
) -> InstanceSettingsResponse:
    """Apply a partial administrative update atomically.

    Administrator privileges and the acting authentication session
    are revalidated within the write transaction.

    Only explicitly supplied fields that differ from their persisted
    values are modified.

    Empty and idempotent updates preserve the configuration timestamps.

    The transaction is committed on success and rolled back on failure.
    """

    try:
        authorize_admin_mutation(
            session=session,
            administrator_id=administrator_id,
            auth_session_id=auth_session_id,
            now=datetime.now(UTC),
        )

        settings = require_instance_settings(session)

        changes = data.model_dump(exclude_unset=True)

        changed = False

        for field, value in changes.items():
            if getattr(settings, field) == value:
                continue

            setattr(settings, field, value)
            changed = True

        if changed:
            session.flush()
            session.refresh(settings)

        response = _build_settings_response(settings)

        session.commit()

        return response

    except DBAPIError as error:
        session.rollback()

        logger.warning("Could not update persistent instance settings.")

        raise InstanceSettingsUnavailableError(
            "Instance settings are temporarily unavailable."
        ) from error

    except Exception:
        session.rollback()
        raise


def get_public_info(
    *,
    session: Session,
) -> PublicInstanceInfoResponse:
    """Return public instance identity and effective registration policy.

    Public registration is available only after initial setup has
    completed and the instance registration policy permits it.

    This operation never creates or modifies persistent settings.

    The caller owns the database transaction.
    """

    try:
        settings = require_instance_settings(session)

        registration_enabled = is_public_registration_enabled(
            session=session,
            settings=settings,
        )

        return PublicInstanceInfoResponse(
            instance_name=settings.instance_name,
            instance_description=settings.instance_description,
            registration_enabled=registration_enabled,
            server_version=get_application_version(),
            api_version=API_VERSION,
        )

    except DBAPIError as error:
        logger.warning("Could not read public instance information.")

        raise InstanceSettingsUnavailableError(
            "Instance information is temporarily unavailable."
        ) from error
