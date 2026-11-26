"""Tests for continent override repository persistence."""

from pathlib import Path
from uuid import UUID

import pytest
from sqlalchemy import event, func, select
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.country import Country
from app.models.user import User
from app.models.user_continent_override import UserContinentOverride
from app.repositories.user_continent_overrides import (
    UserContinentOverrideRepository,
)


@pytest.fixture
def repository_environment(tmp_path: Path):
    """Create a SQLite database with two users and configurable countries."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'continent_repository.db'}")

    @event.listens_for(engine, "connect")
    def enable_foreign_keys(dbapi_connection, connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    Base.metadata.create_all(engine)

    with Session(engine) as session:
        first_user = User(
            username="firstuser",
            display_name="First User",
            password_hash="test-hash",
        )

        second_user = User(
            username="seconduser",
            display_name="Second User",
            password_hash="test-hash",
        )

        session.add_all([first_user, second_user])

        session.add_all(
            [
                Country(
                    code="TR",
                    alpha3_code="TUR",
                    name="Türkiye",
                    continent="Asia",
                ),
                Country(
                    code="RU",
                    alpha3_code="RUS",
                    name="Russian Federation",
                    continent="Europe",
                ),
            ]
        )

        session.commit()

        first_user_id = first_user.id
        second_user_id = second_user.id

    yield engine, first_user_id, second_user_id

    engine.dispose()


def make_repository(session: Session) -> UserContinentOverrideRepository:
    return UserContinentOverrideRepository(session)


def test_missing_override_returns_none(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        assert (
            repository.get_by_user_and_country(
                user_id=user_id,
                country_code="TR",
            )
            is None
        )


def test_upsert_creates_override(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )
        session.commit()

        override = repository.get_by_user_and_country(
            user_id=user_id,
            country_code="TR",
        )

        assert override is not None
        assert override.continent == "Europe"


def test_upsert_updates_existing_override(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )
        session.commit()

        repository.upsert(
            user_id=user_id,
            country_code="TR",
            continent="Asia",
        )
        session.commit()

        override = repository.get_by_user_and_country(
            user_id=user_id,
            country_code="TR",
        )

        assert override is not None
        assert override.continent == "Asia"

        count = session.scalar(
            select(func.count())
            .select_from(UserContinentOverride)
            .where(UserContinentOverride.user_id == user_id)
        )

        assert count == 1


def test_list_by_user_is_ordered(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )

        repository.upsert(
            user_id=user_id,
            country_code="RU",
            continent="Asia",
        )

        session.commit()

        overrides = repository.list_by_user(user_id=user_id)

        assert [override.country_code for override in overrides] == [
            "RU",
            "TR",
        ]


def test_repository_isolates_users(repository_environment) -> None:
    engine, first_user_id, second_user_id = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=first_user_id,
            country_code="TR",
            continent="Europe",
        )

        session.commit()

        assert (
            repository.get_by_user_and_country(
                user_id=second_user_id,
                country_code="TR",
            )
            is None
        )

        assert repository.list_by_user(user_id=second_user_id) == []


def test_delete_removes_override(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )
        session.commit()

        repository.delete(
            user_id=user_id,
            country_code="TR",
        )
        session.commit()

        assert (
            repository.get_by_user_and_country(
                user_id=user_id,
                country_code="TR",
            )
            is None
        )


def test_delete_is_idempotent(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.delete(
            user_id=user_id,
            country_code="TR",
        )

        repository.delete(
            user_id=user_id,
            country_code="TR",
        )

        session.commit()

        assert repository.list_by_user(user_id=user_id) == []


def test_delete_does_not_affect_other_users(repository_environment) -> None:
    engine, first_user_id, second_user_id = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=first_user_id,
            country_code="TR",
            continent="Europe",
        )

        repository.upsert(
            user_id=second_user_id,
            country_code="TR",
            continent="Europe",
        )

        session.commit()

        repository.delete(
            user_id=first_user_id,
            country_code="TR",
        )

        session.commit()

        assert (
            repository.get_by_user_and_country(
                user_id=first_user_id,
                country_code="TR",
            )
            is None
        )

        assert (
            repository.get_by_user_and_country(
                user_id=second_user_id,
                country_code="TR",
            )
            is not None
        )


def test_upsert_does_not_commit_transaction(repository_environment) -> None:
    engine, user_id, _ = repository_environment

    with Session(engine) as session:
        repository = make_repository(session)

        repository.upsert(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )

        session.rollback()

    with Session(engine) as session:
        repository = make_repository(session)

        assert (
            repository.get_by_user_and_country(
                user_id=user_id,
                country_code="TR",
            )
            is None
        )
