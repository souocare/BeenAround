"""Persistence operations for user-specific continent overrides."""

from uuid import UUID

from sqlalchemy import delete, select
from sqlalchemy.dialects.sqlite import insert
from sqlalchemy.orm import Session

from app.models.user_continent_override import UserContinentOverride


class UserContinentOverrideRepository:
    """Read and modify continent overrides owned by one user."""

    def __init__(self, session: Session) -> None:
        self._session = session

    def get_by_user_and_country(
        self,
        *,
        user_id: UUID,
        country_code: str,
    ) -> UserContinentOverride | None:
        """Return the override for one user and country."""

        return self._session.get(
            UserContinentOverride,
            (user_id, country_code),
        )

    def list_by_user(
        self,
        *,
        user_id: UUID,
    ) -> list[UserContinentOverride]:
        """Return the user's overrides ordered by country code."""

        statement = (
            select(UserContinentOverride)
            .where(UserContinentOverride.user_id == user_id)
            .order_by(UserContinentOverride.country_code)
        )

        return list(self._session.scalars(statement).all())

    def upsert(
        self,
        *,
        user_id: UUID,
        country_code: str,
        continent: str,
    ) -> None:
        """Atomically create or update one continent override.

        The caller owns the transaction.
        """

        statement = insert(UserContinentOverride).values(
            user_id=user_id,
            country_code=country_code,
            continent=continent,
        )

        statement = statement.on_conflict_do_update(
            index_elements=[
                UserContinentOverride.user_id,
                UserContinentOverride.country_code,
            ],
            set_={"continent": continent},
        )

        self._session.execute(statement)

    def delete(
        self,
        *,
        user_id: UUID,
        country_code: str,
    ) -> None:
        """Delete an override if it exists.

        Repeated deletion is harmless. The caller owns the transaction.
        """

        statement = delete(UserContinentOverride).where(
            UserContinentOverride.user_id == user_id,
            UserContinentOverride.country_code == country_code,
        )

        self._session.execute(statement)
