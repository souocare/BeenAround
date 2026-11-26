"""Persistence operations for user preferences."""

from collections.abc import Mapping
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.dialects.sqlite import insert
from sqlalchemy.orm import Session

from app.models.user_preferences import UserPreferences


class UserPreferencesRepository:
    """Persistence operations for per-user preferences."""

    def __init__(self, session: Session) -> None:
        self._session = session

    def get_by_user(self, user_id: UUID) -> UserPreferences | None:
        """Return persisted preferences without creating them."""

        return self._session.scalar(
            select(UserPreferences).where(
                UserPreferences.user_id == user_id,
            )
        )

    def apply_patch(
        self,
        *,
        user_id: UUID,
        changes: Mapping[str, str],
    ) -> None:
        """Atomically insert or update only the supplied fields.

        The caller owns the transaction.

        SQLite's ON CONFLICT clause prevents concurrent first-time
        updates from creating duplicate preference records.

        Existing fields not included in changes remain unchanged.
        """

        if not changes:
            return

        insert_values = {
            "user_id": user_id,
            "appearance": "dark",
            "language": "en",
            "distance_unit": "km",
            "country_counting_system": "un195",
            **changes,
        }

        statement = insert(UserPreferences).values(**insert_values)

        statement = statement.on_conflict_do_update(
            index_elements=[UserPreferences.user_id],
            set_=dict(changes),
        )

        self._session.execute(statement)
