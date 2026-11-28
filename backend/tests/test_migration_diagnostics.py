"""Tests for read-only Alembic migration diagnostics."""

from collections.abc import Generator
from pathlib import Path
from unittest.mock import patch

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import inspect, text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.core.config import BACKEND_DIR, get_settings
from app.db.migration_diagnostics import (
    MigrationDiagnostics,
    MigrationStatus,
    get_migration_diagnostics,
)
from app.db.session import create_database_engine


@pytest.fixture
def session() -> Generator[Session, None, None]:
    """Provide an isolated SQLite database."""

    engine = create_database_engine("sqlite:///:memory:")

    try:
        with Session(engine) as db_session:
            yield db_session
    finally:
        engine.dispose()


def create_revision(
    migrations_directory: Path,
    *,
    revision: str,
    down_revision: str | tuple[str, ...] | None,
) -> None:
    """Create a minimal synthetic Alembic revision."""

    versions_directory = migrations_directory / "versions"

    versions_directory.mkdir(
        parents=True,
        exist_ok=True,
    )

    revision_file = versions_directory / f"{revision}.py"

    revision_file.write_text(
        f"revision = {revision!r}\n"
        f"down_revision = {down_revision!r}\n"
        "branch_labels = None\n"
        "depends_on = None\n"
        "\n"
        "def upgrade():\n"
        "    pass\n"
        "\n"
        "def downgrade():\n"
        "    pass\n",
        encoding="utf-8",
    )


@pytest.fixture
def linear_migrations(tmp_path: Path) -> Path:
    """Create a simple three-revision migration history."""

    directory = tmp_path / "migrations"

    create_revision(
        directory,
        revision="revision_a",
        down_revision=None,
    )

    create_revision(
        directory,
        revision="revision_b",
        down_revision="revision_a",
    )

    create_revision(
        directory,
        revision="revision_c",
        down_revision="revision_b",
    )

    return directory


@pytest.fixture
def branched_migrations(tmp_path: Path) -> Path:
    """Create a migration history with two independent heads."""

    directory = tmp_path / "migrations"

    create_revision(
        directory,
        revision="revision_a",
        down_revision=None,
    )

    create_revision(
        directory,
        revision="revision_b",
        down_revision="revision_a",
    )

    create_revision(
        directory,
        revision="revision_c",
        down_revision="revision_a",
    )

    return directory


def set_current_revisions(
    session: Session,
    *revisions: str,
) -> None:
    """Populate the migration version table for testing."""

    session.execute(text("CREATE TABLE alembic_version (version_num VARCHAR(32) PRIMARY KEY)"))

    for revision in revisions:
        session.execute(
            text("INSERT INTO alembic_version (version_num) VALUES (:revision)"),
            {"revision": revision},
        )

    session.commit()


# ---------------------------------------------------------------------------
# Linear migration histories
# ---------------------------------------------------------------------------


def test_database_at_expected_head(
    session: Session,
    linear_migrations: Path,
) -> None:
    set_current_revisions(session, "revision_c")

    assert get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    ) == MigrationDiagnostics(
        status=MigrationStatus.UP_TO_DATE,
        current_revisions=("revision_c",),
        expected_revisions=("revision_c",),
    )


@pytest.mark.parametrize(
    "revision",
    ["revision_a", "revision_b"],
)
def test_database_behind_expected_head(
    session: Session,
    linear_migrations: Path,
    revision: str,
) -> None:
    set_current_revisions(session, revision)

    assert get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    ) == MigrationDiagnostics(
        status=MigrationStatus.BEHIND,
        current_revisions=(revision,),
        expected_revisions=("revision_c",),
    )


def test_database_without_version_table(
    session: Session,
    linear_migrations: Path,
) -> None:
    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    )

    assert diagnostics == MigrationDiagnostics(
        status=MigrationStatus.UNVERSIONED,
        current_revisions=(),
        expected_revisions=("revision_c",),
    )

    assert not inspect(session.connection()).has_table("alembic_version")


def test_database_with_empty_version_table(
    session: Session,
    linear_migrations: Path,
) -> None:
    set_current_revisions(session)

    assert get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    ) == MigrationDiagnostics(
        status=MigrationStatus.UNVERSIONED,
        current_revisions=(),
        expected_revisions=("revision_c",),
    )


def test_database_with_unknown_revision(
    session: Session,
    linear_migrations: Path,
) -> None:
    set_current_revisions(session, "unknown_revision")

    assert get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    ) == MigrationDiagnostics(
        status=MigrationStatus.MISMATCH,
        current_revisions=("unknown_revision",),
        expected_revisions=("revision_c",),
    )


def test_database_with_overlapping_revisions(
    session: Session,
    linear_migrations: Path,
) -> None:
    set_current_revisions(
        session,
        "revision_a",
        "revision_b",
    )

    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    )

    assert diagnostics.status == MigrationStatus.MISMATCH


# ---------------------------------------------------------------------------
# Branched migration histories
# ---------------------------------------------------------------------------


def test_database_at_multiple_expected_heads(
    session: Session,
    branched_migrations: Path,
) -> None:
    set_current_revisions(
        session,
        "revision_c",
        "revision_b",
    )

    assert get_migration_diagnostics(
        session,
        migrations_directory=branched_migrations,
    ) == MigrationDiagnostics(
        status=MigrationStatus.UP_TO_DATE,
        current_revisions=(
            "revision_b",
            "revision_c",
        ),
        expected_revisions=(
            "revision_b",
            "revision_c",
        ),
    )


def test_database_missing_one_expected_branch(
    session: Session,
    branched_migrations: Path,
) -> None:
    set_current_revisions(session, "revision_b")

    assert get_migration_diagnostics(
        session,
        migrations_directory=branched_migrations,
    ) == MigrationDiagnostics(
        status=MigrationStatus.BEHIND,
        current_revisions=("revision_b",),
        expected_revisions=(
            "revision_b",
            "revision_c",
        ),
    )


def test_database_before_branch_point(
    session: Session,
    branched_migrations: Path,
) -> None:
    set_current_revisions(session, "revision_a")

    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=branched_migrations,
    )

    assert diagnostics.status == MigrationStatus.BEHIND


def test_database_with_known_and_unknown_heads(
    session: Session,
    branched_migrations: Path,
) -> None:
    set_current_revisions(
        session,
        "revision_b",
        "unknown_revision",
    )

    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=branched_migrations,
    )

    assert diagnostics.status == MigrationStatus.MISMATCH


# ---------------------------------------------------------------------------
# Unavailable migration information
# ---------------------------------------------------------------------------


def test_missing_migration_directory(
    session: Session,
    tmp_path: Path,
) -> None:
    set_current_revisions(session, "revision_a")

    assert get_migration_diagnostics(
        session,
        migrations_directory=tmp_path / "missing",
    ) == MigrationDiagnostics(
        status=MigrationStatus.UNKNOWN,
        current_revisions=("revision_a",),
        expected_revisions=None,
    )


def test_empty_migration_directory(
    session: Session,
    tmp_path: Path,
) -> None:
    directory = tmp_path / "migrations"

    (directory / "versions").mkdir(parents=True)

    set_current_revisions(session, "revision_a")

    assert get_migration_diagnostics(
        session,
        migrations_directory=directory,
    ) == MigrationDiagnostics(
        status=MigrationStatus.UNKNOWN,
        current_revisions=("revision_a",),
        expected_revisions=(),
    )


def test_invalid_migration_script(
    session: Session,
    tmp_path: Path,
) -> None:
    directory = tmp_path / "migrations"
    versions = directory / "versions"

    versions.mkdir(parents=True)

    (versions / "invalid.py").write_text(
        "this is not valid Python syntax !!!",
        encoding="utf-8",
    )

    set_current_revisions(session, "revision_a")

    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=directory,
    )

    assert diagnostics.status == MigrationStatus.UNKNOWN
    assert diagnostics.current_revisions == ("revision_a",)
    assert diagnostics.expected_revisions is None


def test_database_revision_read_failure(
    session: Session,
    linear_migrations: Path,
) -> None:
    with patch.object(
        session,
        "connection",
        side_effect=OperationalError(
            "SELECT version_num",
            {},
            RuntimeError("Internal database details"),
        ),
    ):
        diagnostics = get_migration_diagnostics(
            session,
            migrations_directory=linear_migrations,
        )

    assert diagnostics == MigrationDiagnostics(
        status=MigrationStatus.UNKNOWN,
        current_revisions=None,
        expected_revisions=("revision_c",),
    )


# ---------------------------------------------------------------------------
# Transaction behaviour
# ---------------------------------------------------------------------------


def test_diagnostics_do_not_commit_pending_changes(
    session: Session,
    linear_migrations: Path,
) -> None:
    set_current_revisions(session, "revision_a")

    session.execute(text("UPDATE alembic_version SET version_num = 'revision_b'"))

    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    )

    assert diagnostics.current_revisions == ("revision_b",)

    session.rollback()

    diagnostics = get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    )

    assert diagnostics.current_revisions == ("revision_a",)


def test_diagnostics_do_not_rollback_pending_changes(
    session: Session,
    linear_migrations: Path,
) -> None:
    set_current_revisions(session, "revision_a")

    session.execute(text("UPDATE alembic_version SET version_num = 'revision_b'"))

    get_migration_diagnostics(
        session,
        migrations_directory=linear_migrations,
    )

    assert (
        session.execute(text("SELECT version_num FROM alembic_version")).scalar_one()
        == "revision_b"
    )

    session.commit()

    assert (
        session.execute(text("SELECT version_num FROM alembic_version")).scalar_one()
        == "revision_b"
    )


# ---------------------------------------------------------------------------
# Real BeenAround migration integration
# ---------------------------------------------------------------------------


def test_real_migrated_database_is_up_to_date(
    tmp_path: Path,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    database_path = tmp_path / "migration_diagnostics.db"
    database_url = f"sqlite:///{database_path}"

    monkeypatch.setenv(
        "BEENAROUND_DATABASE_URL",
        database_url,
    )

    get_settings.cache_clear()

    try:
        config = Config(str(BACKEND_DIR / "alembic.ini"))

        config.set_main_option(
            "script_location",
            str(BACKEND_DIR / "migrations"),
        )

        command.upgrade(config, "head")

        engine = create_database_engine(database_url)

        try:
            with Session(engine) as session:
                diagnostics = get_migration_diagnostics(session)

                assert diagnostics.status == MigrationStatus.UP_TO_DATE

                assert diagnostics.current_revisions
                assert diagnostics.current_revisions == diagnostics.expected_revisions

        finally:
            engine.dispose()

    finally:
        get_settings.cache_clear()
