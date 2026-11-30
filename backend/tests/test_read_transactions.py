"""Tests for consistent SQLite read transactions."""

from pathlib import Path

from sqlalchemy import text

from app.db.read_transactions import sqlite_read_session
from app.db.session import create_database_engine


def test_read_session_preserves_snapshot_during_concurrent_write(
    tmp_path: Path,
) -> None:
    engine = create_database_engine(f"sqlite:///{tmp_path / 'read_snapshot.db'}")

    try:
        with engine.connect() as connection:
            journal_mode = connection.exec_driver_sql("PRAGMA journal_mode=WAL").scalar_one()

            assert journal_mode.lower() == "wal"

        with engine.begin() as connection:
            connection.exec_driver_sql(
                """
                CREATE TABLE snapshot_records (
                    id INTEGER PRIMARY KEY,
                    value TEXT NOT NULL
                )
                """
            )

            connection.exec_driver_sql(
                """
                INSERT INTO snapshot_records (id, value)
                VALUES (1, 'original')
                """
            )

        with sqlite_read_session(engine) as reader:
            initial_value = reader.execute(
                text(
                    """
                    SELECT value
                    FROM snapshot_records
                    WHERE id = 1
                    """
                )
            ).scalar_one()

            assert initial_value == "original"

            # A separate connection commits a change while the
            # original read transaction remains open.

            with engine.begin() as writer:
                writer.exec_driver_sql(
                    """
                    UPDATE snapshot_records
                    SET value = 'updated'
                    WHERE id = 1
                    """
                )

                writer.exec_driver_sql(
                    """
                    INSERT INTO snapshot_records (id, value)
                    VALUES (2, 'new')
                    """
                )

            snapshot_values = (
                reader.execute(
                    text(
                        """
                    SELECT value
                    FROM snapshot_records
                    ORDER BY id
                    """
                    )
                )
                .scalars()
                .all()
            )

            assert snapshot_values == ["original"]

        # A new transaction must observe the committed changes.

        with sqlite_read_session(engine) as reader:
            current_values = (
                reader.execute(
                    text(
                        """
                    SELECT value
                    FROM snapshot_records
                    ORDER BY id
                    """
                    )
                )
                .scalars()
                .all()
            )

            assert current_values == ["updated", "new"]

    finally:
        engine.dispose()
