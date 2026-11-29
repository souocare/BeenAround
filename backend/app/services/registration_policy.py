"""Shared business rules for public registration availability."""

from sqlalchemy.orm import Session

from app.models.instance_settings import InstanceSettings
from app.repositories.users import any_users_exist


def is_public_registration_enabled(
    *,
    session: Session,
    settings: InstanceSettings,
) -> bool:
    """Determine whether public account registration is available.

    Public registration requires both an enabled instance policy
    and a completed initial setup.

    The caller is responsible for loading the current instance settings
    and acquiring a write reservation when this decision authorizes
    a database mutation.
    """

    return (
        settings.allow_public_registration
        and any_users_exist(session)
    )