"""Tests for persistent instance-wide configuration."""

from datetime import datetime
from pathlib import Path

import pytest
from sqlalchemy import func, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.db.session import create_database_engine
from app.models.instance_settings import InstanceSettings


@pytest.fixture
def database_engine(tmp_path: Path):
    """Provide an isolated SQLite instance settings table."""

    engine = create_database_engine(
        f"sqlite:///{tmp_path / 'instance_settings.db'}"
    )

    try:
        InstanceSettings.__table__.create(engine)

        yield engine

    finally:
        engine.dispose()


def test_instance_settings_can_be_persisted(database_engine) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings(
            instance_name="Family Adventures",
            instance_description="Our private travel journal.",
            allow_public_registration=True,
        )

        session.add(settings)
        session.commit()

    with Session(database_engine) as session:
        saved = session.get(InstanceSettings, 1)

        assert saved is not None
        assert saved.id == 1
        assert saved.instance_name == "Family Adventures"
        assert saved.instance_description == "Our private travel journal."
        assert saved.allow_public_registration is True


def test_instance_settings_use_safe_defaults(database_engine) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings()

        session.add(settings)
        session.commit()

        assert settings.id == 1
        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration is False


def test_instance_settings_database_defaults(database_engine) -> None:
    with database_engine.begin() as connection:
        connection.execute(
            text("INSERT INTO instance_settings DEFAULT VALUES")
        )

    with Session(database_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration is False


def test_instance_settings_have_creation_and_update_timestamps(
    database_engine,
) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings()

        session.add(settings)
        session.commit()

        assert isinstance(settings.created_at, datetime)
        assert isinstance(settings.updated_at, datetime)
        assert settings.updated_at >= settings.created_at


def test_schema_creation_does_not_create_settings_record(
    database_engine,
) -> None:
    with Session(database_engine) as session:
        assert session.get(InstanceSettings, 1) is None


def test_duplicate_instance_settings_are_rejected(
    database_engine,
) -> None:
    with Session(database_engine) as session:
        session.add(InstanceSettings())
        session.commit()

    with Session(database_engine) as session:
        session.add(
            InstanceSettings(
                instance_name="Another Instance",
            )
        )

        with pytest.raises(IntegrityError):
            session.commit()

        session.rollback()

    with Session(database_engine) as session:
        count = session.scalar(
            select(func.count()).select_from(InstanceSettings)
        )

        assert count == 1


@pytest.mark.parametrize(
    "invalid_id",
    [
        -1,
        0,
        2,
        100,
    ],
)
def test_instance_settings_reject_non_singleton_ids(
    database_engine,
    invalid_id: int,
) -> None:
    with Session(database_engine) as session:
        session.add(
            InstanceSettings(id=invalid_id)
        )

        with pytest.raises(IntegrityError):
            session.commit()

        session.rollback()

        assert session.scalar(
            select(func.count()).select_from(InstanceSettings)
        ) == 0


@pytest.mark.parametrize(
    "name",
    [
        "A",
        "BeenAround",
        "Family Adventures",
        "A" * 100,
        "As nossas viagens",
        "世界旅行",
    ],
)
def test_valid_instance_names_can_be_persisted(
    database_engine,
    name: str,
) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings(
            instance_name=name,
        )

        session.add(settings)
        session.commit()

        assert settings.instance_name == name


@pytest.mark.parametrize(
    "invalid_name",
    [
        None,
        "",
        " ",
        "   ",
        "A" * 101,
        "A" * 500,
    ],
)
def test_invalid_instance_names_are_rejected(
    database_engine,
    invalid_name: str | None,
) -> None:
    with pytest.raises(IntegrityError):
        with database_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    INSERT INTO instance_settings (
                        id,
                        instance_name
                    )
                    VALUES (1, :name)
                    """
                ),
                {"name": invalid_name},
            )


@pytest.mark.parametrize(
    "description",
    [
        None,
        "",
        "Our travel journal.",
        "A" * 500,
        "As nossas aventuras pelo mundo.",
    ],
)
def test_valid_instance_descriptions_can_be_persisted(
    database_engine,
    description: str | None,
) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings(
            instance_description=description,
        )

        session.add(settings)
        session.commit()

        assert settings.instance_description == description


@pytest.mark.parametrize(
    "length",
    [
        501,
        1000,
    ],
)
def test_oversized_instance_descriptions_are_rejected(
    database_engine,
    length: int,
) -> None:
    with Session(database_engine) as session:
        session.add(
            InstanceSettings(
                instance_description="A" * length,
            )
        )

        with pytest.raises(IntegrityError):
            session.commit()

        session.rollback()


@pytest.mark.parametrize(
    "invalid_value",
    [
        -1,
        2,
        100,
        "true",
        "false",
        "invalid",
        None,
    ],
)
def test_invalid_registration_policy_values_are_rejected(
    database_engine,
    invalid_value,
) -> None:
    with pytest.raises(IntegrityError):
        with database_engine.begin() as connection:
            connection.execute(
                text(
                    """
                    INSERT INTO instance_settings (
                        id,
                        allow_public_registration
                    )
                    VALUES (1, :value)
                    """
                ),
                {"value": invalid_value},
            )


@pytest.mark.parametrize(
    "enabled",
    [
        True,
        False,
    ],
)
def test_registration_policy_can_be_persisted(
    database_engine,
    enabled: bool,
) -> None:
    with Session(database_engine) as session:
        session.add(
            InstanceSettings(
                allow_public_registration=enabled,
            )
        )

        session.commit()

    with Session(database_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.allow_public_registration is enabled


def test_instance_settings_can_be_updated(database_engine) -> None:
    with Session(database_engine) as session:
        session.add(InstanceSettings())
        session.commit()

    with Session(database_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None

        settings.instance_name = "Travel Together"
        settings.instance_description = "A shared travel journal."
        settings.allow_public_registration = True

        session.commit()

    with Session(database_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_name == "Travel Together"
        assert settings.instance_description == "A shared travel journal."
        assert settings.allow_public_registration is True


def test_instance_settings_description_can_be_cleared(
    database_engine,
) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings(
            instance_description="Temporary description.",
        )

        session.add(settings)
        session.commit()

        settings.instance_description = None
        session.commit()

    with Session(database_engine) as session:
        settings = session.get(InstanceSettings, 1)

        assert settings is not None
        assert settings.instance_description is None


def test_updating_settings_does_not_change_creation_timestamp(
    database_engine,
) -> None:
    with Session(database_engine) as session:
        settings = InstanceSettings()

        session.add(settings)
        session.commit()

        created_at = settings.created_at

        settings.instance_name = "Updated Instance"

        session.commit()

        assert settings.created_at == created_at
        assert settings.updated_at >= created_at