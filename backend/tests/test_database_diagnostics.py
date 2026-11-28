"""Tests for read-only database diagnostics."""

from pathlib import Path
from unittest.mock import patch

from sqlalchemy import text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.db.diagnostics import (
    DatabaseDiagnostics,
    DatabaseHealth,
    get_database_diagnostics,
)
from app.db.session import create_database_engine


def test_file_database_is_operational(
    tmp_path: Path,
) -> None:
    database_path = tmp_path / "diagnostics.db"

    engine = create_database_engine(f"sqlite:///{database_path}")

    try:
        with Session(engine) as session:
            session.execute(text("CREATE TABLE example (id INTEGER PRIMARY KEY)"))
            session.commit()

            diagnostics = get_database_diagnostics(session)

            assert diagnostics == DatabaseDiagnostics(
                engine="sqlite",
                health=DatabaseHealth.OPERATIONAL,
                size_bytes=database_path.stat().st_size,
            )

            assert diagnostics.size_bytes is not None
            assert diagnostics.size_bytes > 0

    finally:
        engine.dispose()


def test_in_memory_database_has_no_physical_file_size() -> None:
    engine = create_database_engine("sqlite:///:memory:")

    try:
        with Session(engine) as session:
            assert get_database_diagnostics(session) == DatabaseDiagnostics(
                engine="sqlite",
                health=DatabaseHealth.OPERATIONAL,
                size_bytes=None,
            )

    finally:
        engine.dispose()


def test_database_size_uses_actual_session_connection(
    tmp_path: Path,
) -> None:
    database_path = tmp_path / "actual.db"

    engine = create_database_engine(f"sqlite:///{database_path}")

    try:
        with Session(engine) as session:
            session.execute(text("CREATE TABLE example (id INTEGER PRIMARY KEY)"))
            session.commit()

            diagnostics = get_database_diagnostics(session)

            assert diagnostics.size_bytes == database_path.stat().st_size

    finally:
        engine.dispose()


def test_database_size_excludes_attached_databases(
    tmp_path: Path,
) -> None:
    database_path = tmp_path / "primary.db"
    attached_path = tmp_path / "attached.db"

    engine = create_database_engine(f"sqlite:///{database_path}")

    try:
        with Session(engine) as session:
            session.execute(text("CREATE TABLE example (id INTEGER PRIMARY KEY)"))

            session.execute(
                text("ATTACH DATABASE :filename AS auxiliary"),
                {"filename": str(attached_path)},
            )

            session.execute(
                text("CREATE TABLE auxiliary.example (id INTEGER PRIMARY KEY, payload BLOB)")
            )

            session.execute(
                text("INSERT INTO auxiliary.example (payload) VALUES (zeroblob(65536))")
            )

            session.commit()

            diagnostics = get_database_diagnostics(session)

            assert attached_path.stat().st_size > 0
            assert diagnostics.size_bytes == database_path.stat().st_size

    finally:
        engine.dispose()


def test_file_size_failure_does_not_change_database_health(
    tmp_path: Path,
) -> None:
    database_path = tmp_path / "diagnostics.db"

    engine = create_database_engine(f"sqlite:///{database_path}")

    try:
        with Session(engine) as session:
            session.execute(text("CREATE TABLE example (id INTEGER PRIMARY KEY)"))
            session.commit()

            with patch(
                "app.db.diagnostics.Path.stat",
                side_effect=PermissionError("Access denied"),
            ):
                diagnostics = get_database_diagnostics(session)

            assert diagnostics == DatabaseDiagnostics(
                engine="sqlite",
                health=DatabaseHealth.OPERATIONAL,
                size_bytes=None,
            )

    finally:
        engine.dispose()


def test_unavailable_database_returns_safe_diagnostics() -> None:
    engine = create_database_engine("sqlite:///:memory:")

    try:
        with (
            Session(engine) as session,
            patch.object(
                session,
                "connection",
                side_effect=OperationalError(
                    "SELECT 1",
                    {},
                    RuntimeError("Internal connection details"),
                ),
            ),
        ):
            assert get_database_diagnostics(session) == DatabaseDiagnostics(
                engine="sqlite",
                health=DatabaseHealth.UNAVAILABLE,
                size_bytes=None,
            )

    finally:
        engine.dispose()


def test_unbound_session_returns_unknown_engine() -> None:
    with Session() as session:
        assert get_database_diagnostics(session) == DatabaseDiagnostics(
            engine="unknown",
            health=DatabaseHealth.UNAVAILABLE,
            size_bytes=None,
        )


def test_diagnostics_do_not_commit_pending_changes() -> None:
    engine = create_database_engine("sqlite:///:memory:")

    try:
        with Session(engine) as session:
            session.execute(text("CREATE TABLE example (id INTEGER PRIMARY KEY)"))
            session.commit()

            session.execute(text("INSERT INTO example (id) VALUES (1)"))

            diagnostics = get_database_diagnostics(session)

            assert diagnostics.health == DatabaseHealth.OPERATIONAL
            assert session.in_transaction()

            session.rollback()

            count = session.execute(text("SELECT COUNT(*) FROM example")).scalar_one()

            assert count == 0

    finally:
        engine.dispose()


def test_diagnostics_do_not_rollback_pending_changes() -> None:
    engine = create_database_engine("sqlite:///:memory:")

    try:
        with Session(engine) as session:
            session.execute(text("CREATE TABLE example (id INTEGER PRIMARY KEY)"))
            session.commit()

            session.execute(text("INSERT INTO example (id) VALUES (1)"))

            get_database_diagnostics(session)

            count = session.execute(text("SELECT COUNT(*) FROM example")).scalar_one()

            assert count == 1

            session.commit()

            count = session.execute(text("SELECT COUNT(*) FROM example")).scalar_one()

            assert count == 1

    finally:
        engine.dispose()
