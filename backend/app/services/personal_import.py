"""Application service for previewing and restoring personal travel data."""

from dataclasses import dataclass
from hmac import compare_digest
from uuid import UUID

from sqlalchemy import Engine
from sqlalchemy.orm import Session

from app.db.read_transactions import sqlite_read_session
from app.db.write_transactions import sqlite_write_session
from app.repositories.personal_export import PersonalExportRepository
from app.repositories.personal_import import PersonalImportRepository
from app.repositories.user_preferences import UserPreferencesRepository
from app.schemas.personal_export import (
    ExportPersonalData,
    ExportPreferences,
    PersonalExport,
)
from app.schemas.personal_import import parse_personal_import
from app.services.personal_import_fingerprint import (
    build_import_fingerprint,
)
from app.services.personal_import_plan import PersonalImportPlan
from app.services.personal_import_planning import (
    build_personal_import_plan,
)
from app.services.personal_import_references import (
    CatalogResolutionResult,
    PersonalImportReferenceResolver,
)
from app.services.personal_import_remapping import (
    remap_personal_import,
)
from app.services.personal_import_validation import (
    validate_personal_import,
)
from app.services.user_preferences import UserPreferencesService


class PersonalImportBlockedError(Exception):
    """The current import contains blocking issues."""


class PersonalImportStalePreviewError(Exception):
    """The confirmed import preview is no longer current."""


@dataclass(frozen=True, slots=True)
class PersonalImportPreview:
    """Internal result of a personal import preview."""

    resolution: CatalogResolutionResult
    plan: PersonalImportPlan | None
    preview_token: str | None

    @property
    def can_import(self) -> bool:
        return self.resolution.is_resolved and self.plan is not None and self.plan.can_import

    @property
    def has_changes(self) -> bool:
        return self.plan is not None and self.plan.has_changes


class PersonalImportService:
    """Coordinate validated and transactional personal data imports."""

    def __init__(
        self,
        *,
        engine: Engine,
    ) -> None:
        self._engine = engine

    @staticmethod
    def _parse_document(
        content: bytes,
    ) -> PersonalExport:
        """Parse and validate the source before opening a transaction."""

        document = parse_personal_import(content)

        validate_personal_import(document)

        return document

    @staticmethod
    def _get_existing_data(
        session: Session,
        *,
        user_id: UUID,
    ) -> ExportPersonalData:
        """Read the current user's portable personal history."""

        preferences_service = UserPreferencesService(
            session=session,
            repository=UserPreferencesRepository(session),
        )

        preferences = ExportPreferences.model_validate(
            preferences_service.get_preferences(
                user_id=user_id,
            )
        )

        return PersonalExportRepository(
            session,
        ).get_personal_data(
            user_id=user_id,
            preferences=preferences,
        )

    def _build_preview(
        self,
        session: Session,
        *,
        user_id: UUID,
        content: bytes,
        document: PersonalExport,
        include_preferences: bool,
    ) -> PersonalImportPreview:
        """Build a preview against the current transaction snapshot."""

        repository = PersonalImportRepository(session)

        resolution = PersonalImportReferenceResolver(
            repository,
        ).resolve(
            document,
            include_preferences=include_preferences,
        )

        if not resolution.is_resolved:
            return PersonalImportPreview(
                resolution=resolution,
                plan=None,
                preview_token=None,
            )

        source = remap_personal_import(
            document.data,
            resolution,
            include_preferences=include_preferences,
        )

        existing = self._get_existing_data(
            session,
            user_id=user_id,
        )

        plan = build_personal_import_plan(
            source,
            existing,
            include_preferences=include_preferences,
        )

        preview_token = (
            build_import_fingerprint(
                user_id=user_id,
                content=content,
                existing=existing,
                references=resolution.references,
                include_preferences=include_preferences,
            )
            if plan.can_import
            else None
        )

        return PersonalImportPreview(
            resolution=resolution,
            plan=plan,
            preview_token=preview_token,
        )

    def preview(
        self,
        *,
        user_id: UUID,
        content: bytes,
        include_preferences: bool = False,
    ) -> PersonalImportPreview:
        """Analyze a native import without modifying the database."""

        document = self._parse_document(content)

        with sqlite_read_session(self._engine) as session:
            return self._build_preview(
                session,
                user_id=user_id,
                content=content,
                document=document,
                include_preferences=include_preferences,
            )

    def execute(
        self,
        *,
        user_id: UUID,
        content: bytes,
        preview_token: str,
        include_preferences: bool = False,
    ) -> PersonalImportPlan:
        """Revalidate and atomically execute a confirmed import."""

        document = self._parse_document(content)

        with sqlite_write_session(self._engine) as session:
            preview = self._build_preview(
                session,
                user_id=user_id,
                content=content,
                document=document,
                include_preferences=include_preferences,
            )

            if not preview.can_import or preview.plan is None or preview.preview_token is None:
                raise PersonalImportBlockedError("The import contains blocking issues.")

            if not compare_digest(
                preview.preview_token,
                preview_token,
            ):
                raise PersonalImportStalePreviewError("The import preview is no longer current.")

            PersonalImportRepository(
                session,
            ).persist_plan(
                user_id=user_id,
                plan=preview.plan,
            )

            plan = preview.plan

        # The transaction has committed successfully before returning.
        return plan
