"""Tests for the instance settings database migration."""

from pathlib import Path
from uuid import uuid4

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.instance_settings import InstanceSettings


PREVIOUS_REVISION = "b708dc362b9d"
INSTANCE_SETTINGS_REVISION = "a779c6655743"


@pytest.fixture
def migration_environment(tmp_path: Path, monkeypatch):
    """Provide an isolated SQLite database managed by Alembic."""

    database_path = tmp_path / "instance_settings_migration.db"
    database_url = f"sqlite:///{database_path}"

    monkeypatch.setenv(
        "BEENAROUND_DATABASE_URL",
        database_url,
    )

    get_settings.cache_clear()

    backend_dir = Path(__file__).resolve().parents[1]

    config = Config(str(backend_dir / "alembic.ini"))

    config.set_main_option(
        "script_location",
        str(backend_dir / "migrations"),
    )

    engine = create_engine(database_url)

    try:
        yield config, engine

    finally:
        engine.dispose()
        get_settings.cache_clear()


@pytest.fixture
def migrated_engine(migration_environment):
    """Provide a database upgraded through the instance settings migration."""

    config, engine = migration_environment

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    return engine


def test_fresh_installation_creates_instance_settings(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, "head")

    inspector = inspect(engine)

    assert "instance_settings" in inspector.get_table_names()

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.id == 1
        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration is False
        assert settings.created_at is not None
        assert settings.updated_at is not None


def test_migration_creates_expected_columns(migrated_engine) -> None:
    inspector = inspect(migrated_engine)

    columns = {
        column["name"]: column
        for column in inspector.get_columns("instance_settings")
    }

    assert set(columns) == {
        "id",
        "instance_name",
        "instance_description",
        "allow_public_registration",
        "created_at",
        "updated_at",
    }

    assert columns["id"]["nullable"] is False
    assert columns["instance_name"]["nullable"] is False
    assert columns["instance_description"]["nullable"] is True
    assert columns["allow_public_registration"]["nullable"] is False
    assert columns["created_at"]["nullable"] is False
    assert columns["updated_at"]["nullable"] is False

    assert columns["instance_name"]["type"].length == 100
    assert columns["instance_description"]["type"].length == 500


def test_migration_creates_singleton_primary_key(
    migrated_engine,
) -> None:
    inspector = inspect(migrated_engine)

    primary_key = inspector.get_pk_constraint(
        "instance_settings",
    )

    assert primary_key["constrained_columns"] == ["id"]


def test_migration_creates_expected_check_constraints(
    migrated_engine,
) -> None:
    inspector = inspect(migrated_engine)

    constraints = {
        constraint["name"]
        for constraint in inspector.get_check_constraints(
            "instance_settings",
        )
    }

    assert constraints == {
        "ck_instance_settings_singleton",
        "ck_instance_settings_name_length",
        "ck_instance_settings_description_length",
        "ck_instance_settings_registration_policy",
    }


def test_instance_settings_have_no_user_foreign_keys(
    migrated_engine,
) -> None:
    inspector = inspect(migrated_engine)

    assert inspector.get_foreign_keys("instance_settings") == []


def test_migration_initializes_exactly_one_settings_record(
    migrated_engine,
) -> None:
    with migrated_engine.connect() as connection:
        count = connection.execute(
            text("SELECT COUNT(*) FROM instance_settings")
        ).scalar_one()

        assert count == 1


def test_migration_initialization_is_independent_of_runtime_name(
    migration_environment,
    monkeypatch,
) -> None:
    config, engine = migration_environment

    monkeypatch.setenv(
        "BEENAROUND_APP_NAME",
        "Custom Runtime Name",
    )

    get_settings.cache_clear()

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "BeenAround"


def test_upgrade_preserves_existing_users_and_preferences(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, PREVIOUS_REVISION)

    inspector = inspect(engine)

    assert "instance_settings" not in inspector.get_table_names()

    admin_id = uuid4().hex
    regular_user_id = uuid4().hex

    with engine.begin() as connection:
        connection.execute(
            text(
                """
                INSERT INTO users (
                    id,
                    username,
                    email,
                    display_name,
                    password_hash,
                    is_active,
                    is_admin
                )
                VALUES (
                    :id,
                    :username,
                    :email,
                    :display_name,
                    :password_hash,
                    :is_active,
                    :is_admin
                )
                """
            ),
            [
                {
                    "id": admin_id,
                    "username": "administrator",
                    "email": "admin@example.test",
                    "display_name": "Administrator",
                    "password_hash": "admin-test-hash",
                    "is_active": True,
                    "is_admin": True,
                },
                {
                    "id": regular_user_id,
                    "username": "traveler",
                    "email": "traveler@example.test",
                    "display_name": "Traveler",
                    "password_hash": "traveler-test-hash",
                    "is_active": False,
                    "is_admin": False,
                },
            ],
        )

        connection.execute(
            text(
                """
                INSERT INTO user_preferences (
                    user_id,
                    appearance,
                    language,
                    distance_unit,
                    country_counting_system
                )
                VALUES (
                    :user_id,
                    'light',
                    'en',
                    'mi',
                    'un197'
                )
                """
            ),
            {"user_id": regular_user_id},
        )

        users_before = connection.execute(
            text("SELECT * FROM users ORDER BY id")
        ).all()

        preferences_before = connection.execute(
            text("SELECT * FROM user_preferences ORDER BY user_id")
        ).all()

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    with engine.connect() as connection:
        users_after = connection.execute(
            text("SELECT * FROM users ORDER BY id")
        ).all()

        preferences_after = connection.execute(
            text("SELECT * FROM user_preferences ORDER BY user_id")
        ).all()

        assert users_after == users_before
        assert preferences_after == preferences_before

        settings = connection.execute(
            text(
                """
                SELECT
                    instance_name,
                    instance_description,
                    allow_public_registration
                FROM instance_settings
                WHERE id = 1
                """
            )
        ).one()

        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration == 0

        violations = connection.execute(
            text("PRAGMA foreign_key_check")
        ).all()

        assert violations == []


def test_migrated_database_rejects_duplicate_settings(
    migrated_engine,
) -> None:
    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text("INSERT INTO instance_settings DEFAULT VALUES")
            )


@pytest.mark.parametrize("invalid_id", [-1, 0, 2, 100])
def test_migrated_database_rejects_non_singleton_ids(
    migrated_engine,
    invalid_id: int,
) -> None:
    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    INSERT INTO instance_settings (id)
                    VALUES (:id)
                    """
                ),
                {"id": invalid_id},
            )


@pytest.mark.parametrize(
    "invalid_name",
    [
        None,
        "",
        " ",
        "   ",
        "A" * 101,
    ],
)
def test_migrated_database_rejects_invalid_names(
    migrated_engine,
    invalid_name: str | None,
) -> None:
    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    UPDATE instance_settings
                    SET instance_name = :name
                    WHERE id = 1
                    """
                ),
                {"name": invalid_name},
            )


@pytest.mark.parametrize(
    "invalid_description",
    [
        "A" * 501,
        "A" * 1000,
    ],
)
def test_migrated_database_rejects_oversized_descriptions(
    migrated_engine,
    invalid_description: str,
) -> None:
    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    UPDATE instance_settings
                    SET instance_description = :description
                    WHERE id = 1
                    """
                ),
                {"description": invalid_description},
            )


@pytest.mark.parametrize(
    "invalid_policy",
    [
        None,
        -1,
        2,
        100,
        "true",
        "false",
        "invalid",
    ],
)
def test_migrated_database_rejects_invalid_registration_policy(
    migrated_engine,
    invalid_policy,
) -> None:
    with pytest.raises(IntegrityError):
        with migrated_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    UPDATE instance_settings
                    SET allow_public_registration = :policy
                    WHERE id = 1
                    """
                ),
                {"policy": invalid_policy},
            )


def test_migrated_settings_can_be_updated_through_orm(
    migrated_engine,
) -> None:
    with Session(migrated_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.instance_name = "Family Adventures"
        settings.instance_description = "Our travel journal."
        settings.allow_public_registration = True

        session.commit()

    with Session(migrated_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "Family Adventures"
        assert settings.instance_description == "Our travel journal."
        assert settings.allow_public_registration is True


def test_repeated_upgrade_does_not_reset_instance_settings(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.instance_name = "Customized Instance"
        settings.instance_description = "Customized description."
        settings.allow_public_registration = True

        session.commit()

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "Customized Instance"
        assert settings.instance_description == "Customized description."
        assert settings.allow_public_registration is True

    with engine.connect() as connection:
        count = connection.execute(
            text("SELECT COUNT(*) FROM instance_settings")
        ).scalar_one()

        assert count == 1


def test_downgrade_removes_only_instance_settings(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, PREVIOUS_REVISION)

    tables_before = set(inspect(engine).get_table_names())

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    tables_after_upgrade = set(
        inspect(engine).get_table_names()
    )

    assert tables_after_upgrade == tables_before | {
        "instance_settings",
    }

    command.downgrade(config, PREVIOUS_REVISION)

    tables_after_downgrade = set(
        inspect(engine).get_table_names()
    )

    assert tables_after_downgrade == tables_before

    with engine.connect() as connection:
        violations = connection.execute(
            text("PRAGMA foreign_key_check")
        ).all()

        assert violations == []


def test_reupgrade_restores_safe_default_settings(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.instance_name = "Customized Instance"
        settings.instance_description = "Customized description."
        settings.allow_public_registration = True

        session.commit()

    command.downgrade(config, PREVIOUS_REVISION)

    command.upgrade(config, INSTANCE_SETTINGS_REVISION)

    with Session(engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration is False

    with engine.connect() as connection:
        count = connection.execute(
            text("SELECT COUNT(*) FROM instance_settings")
        ).scalar_one()

        assert count == 1