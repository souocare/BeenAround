"""Read-only diagnostics for Alembic database revisions."""

import logging
from dataclasses import dataclass
from enum import StrEnum
from pathlib import Path

from alembic.config import Config
from alembic.migration import MigrationContext
from alembic.script import ScriptDirectory
from alembic.script.revision import RevisionError
from alembic.util.exc import CommandError
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.core.config import BACKEND_DIR

logger = logging.getLogger(__name__)


class MigrationStatus(StrEnum):
    """Compatibility between database revisions and available migrations."""

    UP_TO_DATE = "up_to_date"
    BEHIND = "behind"
    UNVERSIONED = "unversioned"
    MISMATCH = "mismatch"
    UNKNOWN = "unknown"


@dataclass(frozen=True, slots=True)
class MigrationDiagnostics:
    """Non-sensitive information about the database migration state."""

    status: MigrationStatus
    current_revisions: tuple[str, ...] | None
    expected_revisions: tuple[str, ...] | None


def _get_script_directory(
    migrations_directory: Path,
) -> ScriptDirectory:
    """Load the available Alembic migration scripts."""

    versions_directory = migrations_directory / "versions"

    if not versions_directory.is_dir():
        raise FileNotFoundError("Migration versions directory is unavailable.")

    config = Config()

    config.set_main_option(
        "script_location",
        str(migrations_directory),
    )

    return ScriptDirectory.from_config(config)


def _get_current_revisions(
    session: Session,
) -> tuple[str, ...]:
    """Read the migration revisions from the current database connection."""

    context = MigrationContext.configure(session.connection())

    return tuple(sorted(context.get_current_heads()))


def _classify_migration_status(
    scripts: ScriptDirectory,
    current_revisions: tuple[str, ...],
    expected_revisions: tuple[str, ...],
) -> MigrationStatus:
    """Classify the database revision state against the migration graph."""

    if not expected_revisions:
        return MigrationStatus.UNKNOWN

    if not current_revisions:
        return MigrationStatus.UNVERSIONED

    if current_revisions == expected_revisions:
        return MigrationStatus.UP_TO_DATE

    available_revisions = {revision.revision for revision in scripts.walk_revisions()}

    if not set(current_revisions).issubset(available_revisions):
        return MigrationStatus.MISMATCH

    try:
        # Validate that the current revisions represent a compatible
        # lower boundary of the available migration graph.
        pending_revisions = tuple(
            scripts.iterate_revisions(
                expected_revisions,
                current_revisions,
                implicit_base=True,
            )
        )
    except (CommandError, RevisionError):
        return MigrationStatus.MISMATCH

    if pending_revisions:
        return MigrationStatus.BEHIND

    return MigrationStatus.MISMATCH


def get_migration_diagnostics(
    session: Session,
    *,
    migrations_directory: Path | None = None,
) -> MigrationDiagnostics:
    """Inspect migration revisions without modifying the database."""

    if migrations_directory is None:
        migrations_directory = BACKEND_DIR / "migrations"

    current_revisions = None
    expected_revisions = None
    scripts = None

    try:
        current_revisions = _get_current_revisions(session)
    except SQLAlchemyError:
        logger.warning("Could not read the current database migration revisions.")

    try:
        scripts = _get_script_directory(migrations_directory)

        expected_revisions = tuple(sorted(scripts.get_heads()))

    except (
        OSError,
        ImportError,
        SyntaxError,
        CommandError,
        RevisionError,
    ):
        logger.warning("Could not load the available database migration revisions.")

    if scripts is None or current_revisions is None or expected_revisions is None:
        return MigrationDiagnostics(
            status=MigrationStatus.UNKNOWN,
            current_revisions=current_revisions,
            expected_revisions=expected_revisions,
        )

    try:
        status = _classify_migration_status(
            scripts,
            current_revisions,
            expected_revisions,
        )
    except (CommandError, RevisionError):
        status = MigrationStatus.UNKNOWN

    return MigrationDiagnostics(
        status=status,
        current_revisions=current_revisions,
        expected_revisions=expected_revisions,
    )
