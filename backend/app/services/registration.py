"""Transactional application service for public account registration."""

import logging

from sqlalchemy import text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.orm import Session

from app.schemas.registration import (
    RegistrationRequest,
    RegistrationResponse,
)
from app.services.instance_settings import (
    InstanceSettingsUnavailableError,
    require_instance_settings,
)
from app.services.registration_policy import is_public_registration_enabled
from app.services.user_creation import (
    UserIdentityConflictError,
    create_user,
)


logger = logging.getLogger(__name__)


class RegistrationUnavailableError(Exception):
    """Public registration is not currently permitted."""


class RegistrationIdentityConflictError(Exception):
    """The requested account identity is already registered."""


class RegistrationServiceUnavailableError(Exception):
    """Public registration cannot currently be completed."""


def register_user(
    *,
    session: Session,
    data: RegistrationRequest,
) -> RegistrationResponse:
    """Register an active, non-administrator account atomically.

    The caller must provide a dedicated request session without
    pending changes or an existing database write transaction.

    SQLite's write reservation is acquired before reading the instance
    configuration or evaluating account identity conflicts.

    Public registration is permitted only after initial setup has
    completed and the persisted instance policy allows it.

    Registration never creates an authentication session.

    The response is constructed before commit and returned only
    after the transaction commits successfully.
    """

    try:
        session.execute(text("BEGIN IMMEDIATE"))

        settings = require_instance_settings(session)

        if not is_public_registration_enabled(
            session=session,
            settings=settings,
        ):
            raise RegistrationUnavailableError(
                "Public registration is not available."
            )

        user = create_user(
            session=session,
            username=data.username,
            email=data.email,
            display_name=data.display_name,
            password=data.password.get_secret_value(),
            is_active=True,
            is_admin=False,
        )

        response = RegistrationResponse.model_validate(user)

        session.commit()

        return response

    except UserIdentityConflictError as error:
        session.rollback()

        raise RegistrationIdentityConflictError(
            "Username or email already exists."
        ) from error

    except InstanceSettingsUnavailableError as error:
        session.rollback()

        raise RegistrationServiceUnavailableError(
            "Public registration is temporarily unavailable."
        ) from error

    except DBAPIError as error:
        session.rollback()

        logger.warning(
            "Could not complete public account registration."
        )

        raise RegistrationServiceUnavailableError(
            "Public registration is temporarily unavailable."
        ) from error

    except Exception:
        session.rollback()
        raise