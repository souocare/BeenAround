"""Read-only diagnostics for the application's database."""

from dataclasses import dataclass
from enum import StrEnum
from pathlib import Path

from sqlalchemy import text
from sqlalchemy.engine import Connection
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session


class DatabaseHealth(StrEnum):
    """Database connectivity status."""

    OPERATIONAL = "operational"
    UNAVAILABLE = "unavailable"


@dataclass(frozen=True, slots=True)
class DatabaseDiagnostics:
    """Non-sensitive information about the connected database."""

    engine: str
    health: DatabaseHealth
    size_bytes: int | None


def _get_sqlite_file_size(
    connection: Connection,
) -> int | None:
    """Return the physical size of the primary SQLite database file."""

    try:
        databases = connection.exec_driver_sql("PRAGMA database_list").all()

        for _, name, filename in databases:
            if name != "main":
                continue

            if not filename:
                return None

            return Path(filename).stat().st_size

    except (SQLAlchemyError, OSError):
        return None

    return None


def get_database_diagnostics(
    session: Session,
) -> DatabaseDiagnostics:
    """Inspect database connectivity and supported storage information."""

    try:
        engine = session.get_bind().dialect.name
    except SQLAlchemyError:
        return DatabaseDiagnostics(
            engine="unknown",
            health=DatabaseHealth.UNAVAILABLE,
            size_bytes=None,
        )

    try:
        connection = session.connection()
        result = connection.execute(text("SELECT 1")).scalar_one()

    except SQLAlchemyError:
        return DatabaseDiagnostics(
            engine=engine,
            health=DatabaseHealth.UNAVAILABLE,
            size_bytes=None,
        )

    if result != 1:
        return DatabaseDiagnostics(
            engine=engine,
            health=DatabaseHealth.UNAVAILABLE,
            size_bytes=None,
        )

    size_bytes = None

    if engine == "sqlite":
        size_bytes = _get_sqlite_file_size(connection)

    return DatabaseDiagnostics(
        engine=engine,
        health=DatabaseHealth.OPERATIONAL,
        size_bytes=size_bytes,
    )
