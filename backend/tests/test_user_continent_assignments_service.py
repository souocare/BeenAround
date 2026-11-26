"""Tests for user-specific continent assignment business rules."""

import json
from pathlib import Path

import pytest
from sqlalchemy import event
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.country import Country
from app.models.user import User
from app.repositories.user_continent_overrides import (
    UserContinentOverrideRepository,
)
from app.services.continent_assignment_policy import (
    CONTINENT_ASSIGNMENT_OPTIONS,
    ContinentAssignmentError,
)
from app.services.user_continent_assignments import (
    UserContinentAssignmentsService,
)


@pytest.fixture
def assignment_environment(tmp_path: Path):
    """Create a database with two users and the configurable countries."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'continent_assignments.db'}")

    @event.listens_for(engine, "connect")
    def enable_foreign_keys(dbapi_connection, connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    Base.metadata.create_all(engine)

    catalog_path = Path(__file__).resolve().parents[1] / "app" / "data" / "countries.json"

    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))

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

        for entry in catalog:
            if entry["code"] in CONTINENT_ASSIGNMENT_OPTIONS:
                session.add(
                    Country(
                        code=entry["code"],
                        name=entry["name"],
                        alpha3_code=entry["alpha3_code"],
                        continent=entry["continent"],
                    )
                )

        session.commit()

        first_user_id = first_user.id
        second_user_id = second_user.id

    yield engine, first_user_id, second_user_id

    engine.dispose()


def make_service(session: Session) -> UserContinentAssignmentsService:
    return UserContinentAssignmentsService(
        session=session,
        repository=UserContinentOverrideRepository(session),
    )


def test_list_assignments_returns_all_configurable_countries(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        assignments = make_service(session).list_assignments(
            user_id=user_id,
        )

        assert len(assignments) == 8

        assert {item.country_code for item in assignments} == set(CONTINENT_ASSIGNMENT_OPTIONS)

        assert all(not item.is_overridden for item in assignments)

        assert all(item.effective_continent == item.default_continent for item in assignments)


def test_set_assignment_creates_effective_override(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        assignment = make_service(session).set_assignment(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )

        assert assignment.default_continent == "Asia"
        assert assignment.effective_continent == "Europe"
        assert assignment.is_overridden is True

        persisted = UserContinentOverrideRepository(session).get_by_user_and_country(
            user_id=user_id,
            country_code="TR",
        )

        assert persisted is not None
        assert persisted.continent == "Europe"


def test_setting_default_continent_removes_override(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        service.set_assignment(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )

        assignment = service.set_assignment(
            user_id=user_id,
            country_code="TR",
            continent="Asia",
        )

        assert assignment.effective_continent == "Asia"
        assert assignment.is_overridden is False

        persisted = UserContinentOverrideRepository(session).get_by_user_and_country(
            user_id=user_id,
            country_code="TR",
        )

        assert persisted is None


def test_reset_assignment_is_idempotent(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        first = service.reset_assignment(
            user_id=user_id,
            country_code="RU",
        )

        second = service.reset_assignment(
            user_id=user_id,
            country_code="RU",
        )

        assert first == second
        assert first.effective_continent == "Europe"
        assert first.is_overridden is False


def test_invalid_continent_is_rejected(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        with pytest.raises(ContinentAssignmentError):
            service.set_assignment(
                user_id=user_id,
                country_code="TR",
                continent="Africa",
            )

        assert UserContinentOverrideRepository(session).list_by_user(user_id=user_id) == []


def test_non_configurable_country_is_rejected(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        with pytest.raises(ContinentAssignmentError):
            service.set_assignment(
                user_id=user_id,
                country_code="PT",
                continent="Asia",
            )


def test_assignments_are_isolated_between_users(
    assignment_environment,
) -> None:
    engine, first_user_id, second_user_id = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        service.set_assignment(
            user_id=first_user_id,
            country_code="TR",
            continent="Europe",
        )

        first = {
            item.country_code: item
            for item in service.list_assignments(
                user_id=first_user_id,
            )
        }

        second = {
            item.country_code: item
            for item in service.list_assignments(
                user_id=second_user_id,
            )
        }

        assert first["TR"].effective_continent == "Europe"
        assert first["TR"].is_overridden is True

        assert second["TR"].effective_continent == "Asia"
        assert second["TR"].is_overridden is False


def test_catalog_continent_is_not_modified(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        service.set_assignment(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )

        country = session.get(Country, "TR")

        assert country is not None
        assert country.continent == "Asia"


def test_assignments_survive_new_database_session(
    assignment_environment,
) -> None:
    engine, user_id, _ = assignment_environment

    with Session(engine) as session:
        make_service(session).set_assignment(
            user_id=user_id,
            country_code="TR",
            continent="Europe",
        )

    with Session(engine) as session:
        assignments = {
            item.country_code: item
            for item in make_service(session).list_assignments(
                user_id=user_id,
            )
        }

        assert assignments["TR"].effective_continent == "Europe"
        assert assignments["TR"].is_overridden is True


def test_reset_does_not_remove_other_user_override(
    assignment_environment,
) -> None:
    engine, first_user_id, second_user_id = assignment_environment

    with Session(engine) as session:
        service = make_service(session)

        service.set_assignment(
            user_id=first_user_id,
            country_code="TR",
            continent="Europe",
        )

        service.reset_assignment(
            user_id=second_user_id,
            country_code="TR",
        )

        first_assignments = {
            item.country_code: item
            for item in service.list_assignments(
                user_id=first_user_id,
            )
        }

        assert first_assignments["TR"].effective_continent == "Europe"
        assert first_assignments["TR"].is_overridden is True
