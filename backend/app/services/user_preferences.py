"""Application services for authenticated user preferences."""

from collections.abc import Mapping
from dataclasses import dataclass
from uuid import UUID

from sqlalchemy.orm import Session

from app.models.user_preferences import (
    AppearancePreference,
    DistanceUnit,
    LanguagePreference,
)
from app.repositories.user_preferences import UserPreferencesRepository
from app.models.user_preferences import (
    AppearancePreference,
    CountryCountingSystem,
    DistanceUnit,
    LanguagePreference,
)


@dataclass(frozen=True, slots=True)
class UserPreferenceValues:
    """Effective preferences returned to application callers."""

    appearance: AppearancePreference
    language: LanguagePreference
    distance_unit: DistanceUnit
    country_counting_system: CountryCountingSystem


DEFAULT_PREFERENCES = UserPreferenceValues(
    appearance=AppearancePreference.DARK,
    language=LanguagePreference.ENGLISH,
    distance_unit=DistanceUnit.KILOMETERS,
    country_counting_system=CountryCountingSystem.UN_195,
)


class UserPreferencesService:
    """Read and update preferences belonging to one user."""

    def __init__(
        self,
        *,
        session: Session,
        repository: UserPreferencesRepository,
    ) -> None:
        self._session = session
        self._repository = repository

    def get_preferences(
        self,
        *,
        user_id: UUID,
    ) -> UserPreferenceValues:
        """Return effective preferences without modifying the database."""

        preferences = self._repository.get_by_user(user_id)

        if preferences is None:
            return DEFAULT_PREFERENCES

        return UserPreferenceValues(
            appearance=preferences.appearance,
            language=preferences.language,
            distance_unit=preferences.distance_unit,
            country_counting_system=preferences.country_counting_system,
        )

    def update_preferences(
        self,
        *,
        user_id: UUID,
        changes: Mapping[str, str],
    ) -> UserPreferenceValues:
        """Apply a partial update and return the persisted values."""

        if not changes:
            return self.get_preferences(user_id=user_id)

        try:
            self._repository.apply_patch(
                user_id=user_id,
                changes=changes,
            )

            self._session.commit()

        except Exception:
            self._session.rollback()
            raise

        return self.get_preferences(user_id=user_id)
