"""Tests for instance settings persistence operations."""

from datetime import UTC, datetime, timedelta
from pathlib import Path

import pytest
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.session import create_database_engine
from app.models.instance_settings import InstanceSettings
from app.repositories.instance_settings import (
    INSTANCE_SETTINGS_ID,
    InstanceSettingsRepository,
)


ORIGINAL_TIMESTAMP = datetime(
    2026,
    11,
    27,
    12,
    0,
    tzinfo=UTC,
)


@pytest.fixture
def engine(tmp_path: Path):
    """Provide an isolated database without implicit configuration."""

    database_engine = create_database_engine(
        f"sqlite:///{tmp_path / 'instance_settings_repository.db'}"
    )

    InstanceSettings.__table__.create(database_engine)

    try:
        yield database_engine

    finally:
        database_engine.dispose()


@pytest.fixture
def seeded_engine(engine):
    """Provide a database containing the instance settings singleton."""

    with Session(engine) as session:
        settings = InstanceSettings(
            id=INSTANCE_SETTINGS_ID,
            instance_name="BeenAround",
            instance_description=None,
            allow_public_registration=False,
            created_at=ORIGINAL_TIMESTAMP,
            updated_at=ORIGINAL_TIMESTAMP,
        )

        session.add(settings)
        session.commit()

    return engine


def test_singleton_identifier_matches_model_default() -> None:
    assert INSTANCE_SETTINGS_ID == 1

    assert (
        InstanceSettings.__table__.c.id.default.arg
        == INSTANCE_SETTINGS_ID
    )


def test_repository_returns_persisted_settings(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        settings = repository.get_settings()

        assert settings is not None
        assert settings.id == INSTANCE_SETTINGS_ID
        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration is False


def test_repository_returns_none_when_settings_are_missing(
    engine,
) -> None:
    with Session(engine) as session:
        repository = InstanceSettingsRepository(session)

        assert repository.get_settings() is None


def test_missing_settings_are_not_created_implicitly(
    engine,
) -> None:
    with Session(engine) as session:
        repository = InstanceSettingsRepository(session)

        assert repository.get_settings() is None
        assert repository.get_settings() is None

        session.commit()

    with Session(engine) as session:
        count = session.scalar(
            select(func.count()).select_from(InstanceSettings)
        )

        assert count == 0


def test_repository_returns_customized_settings(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        settings = session.get(
            InstanceSettings,
            INSTANCE_SETTINGS_ID,
        )

        assert settings is not None

        settings.instance_name = "Family Adventures"
        settings.instance_description = "Our travel journal."
        settings.allow_public_registration = True

        session.commit()

    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        settings = repository.get_settings()

        assert settings is not None
        assert settings.instance_name == "Family Adventures"
        assert settings.instance_description == "Our travel journal."
        assert settings.allow_public_registration is True


def test_repeated_reads_return_same_singleton(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        first = repository.get_settings()
        second = repository.get_settings()

        assert first is not None
        assert second is not None

        assert first.id == second.id
        assert first is second


def test_repository_reads_do_not_create_additional_records(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        for _ in range(5):
            assert repository.get_settings() is not None

        session.commit()

    with Session(seeded_engine) as session:
        count = session.scalar(
            select(func.count()).select_from(InstanceSettings)
        )

        assert count == 1


def test_repository_reads_preserve_timestamps(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        settings = repository.get_settings()

        assert settings is not None

        original_created_at = settings.created_at
        original_updated_at = settings.updated_at

        assert repository.get_settings() is not None

        session.commit()

    with Session(seeded_engine) as session:
        settings = InstanceSettingsRepository(
            session,
        ).get_settings()

        assert settings is not None
        assert settings.created_at == original_created_at
        assert settings.updated_at == original_updated_at


def test_repository_reads_preserve_registration_policy(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        settings = session.get(
            InstanceSettings,
            INSTANCE_SETTINGS_ID,
        )

        assert settings is not None

        settings.allow_public_registration = True

        session.commit()

    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        for _ in range(3):
            settings = repository.get_settings()

            assert settings is not None
            assert settings.allow_public_registration is True

        session.commit()

    with Session(seeded_engine) as session:
        settings = InstanceSettingsRepository(
            session,
        ).get_settings()

        assert settings is not None
        assert settings.allow_public_registration is True


def test_repository_returns_managed_entity(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        settings = repository.get_settings()

        assert settings is not None
        assert settings in session

        settings.instance_name = "Travel Together"

        session.commit()

    with Session(seeded_engine) as session:
        settings = InstanceSettingsRepository(
            session,
        ).get_settings()

        assert settings is not None
        assert settings.instance_name == "Travel Together"


def test_repository_does_not_commit_caller_transaction(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        settings = repository.get_settings()

        assert settings is not None

        settings.instance_name = "Uncommitted name"

        session.flush()

        assert session.in_transaction()

        # Reading the singleton must not commit the pending transaction.
        assert repository.get_settings() is not None

        with Session(seeded_engine) as observer:
            persisted = InstanceSettingsRepository(
                observer,
            ).get_settings()

            assert persisted is not None
            assert persisted.instance_name == "BeenAround"

        session.rollback()


def test_repository_respects_caller_rollback(
    seeded_engine,
) -> None:
    with Session(seeded_engine) as session:
        repository = InstanceSettingsRepository(session)

        settings = repository.get_settings()

        assert settings is not None

        settings.instance_name = "Discarded name"
        settings.instance_description = "Discarded description"
        settings.allow_public_registration = True

        session.flush()
        session.rollback()

    with Session(seeded_engine) as session:
        settings = InstanceSettingsRepository(
            session,
        ).get_settings()

        assert settings is not None
        assert settings.instance_name == "BeenAround"
        assert settings.instance_description is None
        assert settings.allow_public_registration is False


def test_repository_refreshes_cached_instance_name(
    seeded_engine,
) -> None:
    with Session(
        seeded_engine,
        expire_on_commit=False,
    ) as first_session:
        repository = InstanceSettingsRepository(first_session)

        cached = repository.get_settings()

        assert cached is not None
        assert cached.instance_name == "BeenAround"

        first_session.commit()

        with Session(seeded_engine) as second_session:
            current = InstanceSettingsRepository(
                second_session,
            ).get_settings()

            assert current is not None

            current.instance_name = "Updated elsewhere"

            second_session.commit()

        assert cached.instance_name == "BeenAround"

        refreshed = repository.get_settings()

        assert refreshed is cached
        assert refreshed.instance_name == "Updated elsewhere"


def test_repository_refreshes_cached_registration_policy(
    seeded_engine,
) -> None:
    with Session(
        seeded_engine,
        expire_on_commit=False,
    ) as first_session:
        repository = InstanceSettingsRepository(first_session)

        cached = repository.get_settings()

        assert cached is not None
        assert cached.allow_public_registration is False

        first_session.commit()

        with Session(seeded_engine) as second_session:
            current = InstanceSettingsRepository(
                second_session,
            ).get_settings()

            assert current is not None

            current.allow_public_registration = True

            second_session.commit()

        assert cached.allow_public_registration is False

        refreshed = repository.get_settings()

        assert refreshed is cached
        assert refreshed.allow_public_registration is True


def test_repository_refreshes_cached_description(
    seeded_engine,
) -> None:
    with Session(
        seeded_engine,
        expire_on_commit=False,
    ) as first_session:
        repository = InstanceSettingsRepository(first_session)

        cached = repository.get_settings()

        assert cached is not None
        assert cached.instance_description is None

        first_session.commit()

        with Session(seeded_engine) as second_session:
            current = InstanceSettingsRepository(
                second_session,
            ).get_settings()

            assert current is not None

            current.instance_description = "A new description."

            second_session.commit()

        assert cached.instance_description is None

        refreshed = repository.get_settings()

        assert refreshed is cached
        assert refreshed.instance_description == "A new description."


def test_repository_refreshes_cached_timestamp(
    seeded_engine,
) -> None:
    with Session(
        seeded_engine,
        expire_on_commit=False,
    ) as first_session:
        repository = InstanceSettingsRepository(first_session)

        cached = repository.get_settings()

        assert cached is not None

        original_updated_at = cached.updated_at

        first_session.commit()

        with Session(seeded_engine) as second_session:
            current = InstanceSettingsRepository(
                second_session,
            ).get_settings()

            assert current is not None

            current.instance_name = "Updated instance"
            current.updated_at = ORIGINAL_TIMESTAMP + timedelta(days=1)

            second_session.commit()

        assert cached.updated_at == original_updated_at

        refreshed = repository.get_settings()

        assert refreshed is not None
        assert refreshed.updated_at > original_updated_at


def test_repository_detects_removed_singleton(
    seeded_engine,
) -> None:
    with Session(
        seeded_engine,
        expire_on_commit=False,
    ) as first_session:
        repository = InstanceSettingsRepository(first_session)

        cached = repository.get_settings()

        assert cached is not None

        first_session.commit()

        with Session(seeded_engine) as second_session:
            settings = InstanceSettingsRepository(
                second_session,
            ).get_settings()

            assert settings is not None

            second_session.delete(settings)
            second_session.commit()

        assert repository.get_settings() is None

    with Session(seeded_engine) as session:
        count = session.scalar(
            select(func.count()).select_from(InstanceSettings)
        )

        assert count == 0