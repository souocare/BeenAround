"""Shared SQLite read transaction utilities."""

from collections.abc import Iterator
from contextlib import contextmanager

from sqlalchemy import Engine
from sqlalchemy.orm import Session


@contextmanager
def sqlite_read_session(engine: Engine) -> Iterator[Session]:
    """Open a dedicated SQLite transaction for consistent reads.

    An explicit BEGIN ensures that subsequent SELECT statements
    observe the same database snapshot, including when the SQLite
    driver uses legacy transaction control.

    The transaction does not reserve the writer lock.

    Changes are never committed by this context manager.
    """

    if engine.dialect.name != "sqlite":
        raise RuntimeError("This read transaction strategy requires SQLite.")

    with engine.connect() as connection:
        connection.exec_driver_sql("BEGIN")

        try:
            with Session(
                bind=connection,
                autoflush=False,
                expire_on_commit=False,
            ) as session:
                yield session

        finally:
            connection.rollback()
