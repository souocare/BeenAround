"""Persistence operations for instance-wide settings."""

from sqlalchemy.orm import Session

from app.models.instance_settings import InstanceSettings


INSTANCE_SETTINGS_ID = 1


class InstanceSettingsRepository:
    """Access the persistent singleton instance configuration."""

    def __init__(self, session: Session) -> None:
        self._session = session

    def get_settings(self) -> InstanceSettings | None:
        """Return the persisted instance settings without creating them.

        The singleton is initialized by Alembic.

        A missing record indicates an unavailable instance configuration,
        rather than an opportunity to create default settings.

        Always reload the persisted values to avoid returning stale
        settings from the session's identity map.

        The caller owns the database transaction.
        """

        return self._session.get(
            InstanceSettings,
            INSTANCE_SETTINGS_ID,
            populate_existing=True,
        )