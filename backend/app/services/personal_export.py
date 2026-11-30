"""Application service for portable personal travel-data exports."""

from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import Engine

from app.db.read_transactions import sqlite_read_session
from app.repositories.personal_export import PersonalExportRepository
from app.repositories.user_preferences import UserPreferencesRepository
from app.schemas.personal_export import (
    PERSONAL_EXPORT_FORMAT,
    PERSONAL_EXPORT_SCHEMA_VERSION,
    ExportPreferences,
    PersonalExport,
)
from app.services.user_preferences import UserPreferencesService


class PersonalExportService:
    """Build a consistent, versioned personal export document."""

    def __init__(
        self,
        *,
        engine: Engine,
    ) -> None:
        self._engine = engine

    def export(
        self,
        *,
        user_id: UUID,
    ) -> PersonalExport:
        """Export the complete travel dataset belonging to one user.

        All personal records, preferences and catalog references are
        read within the same database transaction.

        Authentication and authorization are the responsibility of
        the calling application boundary.
        """

        with sqlite_read_session(self._engine) as session:
            repository = PersonalExportRepository(session)

            preferences_service = UserPreferencesService(
                session=session,
                repository=UserPreferencesRepository(session),
            )

            preferences = ExportPreferences.model_validate(
                preferences_service.get_preferences(
                    user_id=user_id,
                )
            )

            data = repository.get_personal_data(
                user_id=user_id,
                preferences=preferences,
            )

            reference_data = repository.get_reference_data(
                data=data,
            )

            return PersonalExport(
                format=PERSONAL_EXPORT_FORMAT,
                schema_version=PERSONAL_EXPORT_SCHEMA_VERSION,
                exported_at=datetime.now(UTC),
                reference_data=reference_data,
                data=data,
            )
