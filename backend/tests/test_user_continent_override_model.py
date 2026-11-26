"""Tests for the user continent overrides database model."""

from pathlib import Path
from uuid import uuid4

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import (
    create_engine,
    inspect,
    text,
)
from sqlalchemy.exc import IntegrityError

from app.core.config import get_settings


BACKEND_ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture
def migrated_engine(tmp_path: Path, monkeypatch):
    """Create an isolated database using the complete migration history."""

    database_path = tmp_path / "continent_overrides.db"
    database_url = f"sqlite:///{database_path}"

    monkeypatch.setenv(
        "BEENAROUND_DATABASE_URL",
        database_url,
    )

    get_settings.cache_clear()

    config = Config(str(BACKEND_ROOT / "alembic.ini"))
    config.set_main_option(
        "script_location",
        str(BACKEND_ROOT / "migrations"),
    )

    try:
        command.upgrade(config, "head")

        engine = create_engine(database_url)

        try:
            # SQLite foreign keys must be enabled for each connection.
            from sqlalchemy import event

            @event.listens_for(engine, "connect")
            def enable_foreign_keys(dbapi_connection, connection_record):
                cursor = dbapi_connection.cursor()
                cursor.execute("PRAGMA foreign_keys=ON")
                cursor.close()

            yield engine
        finally:
            engine.dispose()

    finally:
        get_settings.cache_clear()


def test_continent_overrides_table_exists(migrated_engine) -> None:
    inspector = inspect(migrated_engine)

    assert "user_continent_overrides" in inspector.get_table_names()

    columns = {
        column["name"]: column for column in inspector.get_columns("user_continent_overrides")
    }

    assert set(columns) == {
        "user_id",
        "country_code",
        "continent",
    }

    assert all(not column["nullable"] for column in columns.values())


def test_continent_overrides_have_composite_primary_key(
    migrated_engine,
) -> None:
    inspector = inspect(migrated_engine)

    primary_key = inspector.get_pk_constraint("user_continent_overrides")

    assert primary_key["constrained_columns"] == [
        "user_id",
        "country_code",
    ]


def test_continent_overrides_have_expected_foreign_keys(
    migrated_engine,
) -> None:
    inspector = inspect(migrated_engine)

    foreign_keys = inspector.get_foreign_keys("user_continent_overrides")

    by_column = {foreign_key["constrained_columns"][0]: foreign_key for foreign_key in foreign_keys}

    assert by_column["user_id"]["referred_table"] == "users"
    assert by_column["country_code"]["referred_table"] == "countries"

    assert by_column["user_id"]["options"]["ondelete"] == "CASCADE"
    assert by_column["country_code"]["options"]["ondelete"] == "RESTRICT"


def test_continent_overrides_reject_missing_user(
    migrated_engine,
) -> None:
    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    INSERT INTO user_continent_overrides (
                        user_id,
                        country_code,
                        continent
                    )
                    VALUES (:user_id, 'TR', 'Europe')
                    """
                ),
                {"user_id": uuid4().hex},
            )


def test_continent_overrides_reject_missing_country(
    migrated_engine,
) -> None:
    # An existing user is required to isolate the country FK.
    user_id = uuid4().hex
    with migrated_engine.begin() as connection:
        connection.execute(
            text(
                """
                INSERT INTO users (
                    id,
                    username,
                    password_hash,
                    is_active,
                    is_admin
                )
                VALUES (
                    :user_id,
                    'overrideuser',
                    'test-hash',
                    1,
                    0
                )
                """
            ),
            {"user_id": user_id},
        )

    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    INSERT INTO user_continent_overrides (
                        user_id,
                        country_code,
                        continent
                    )
                    VALUES (:user_id, 'ZZ', 'Europe')
                    """
                ),
                {"user_id": user_id},
            )
