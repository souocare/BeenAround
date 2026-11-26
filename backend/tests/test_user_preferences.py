"""Tests for per-user preference persistence and application services."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from threading import Barrier
from uuid import UUID

import pytest
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.models.user import User
from app.models.user_preferences import (
    AppearancePreference,
    CountryCountingSystem,
    DistanceUnit,
    LanguagePreference,
    UserPreferences,
)
from app.repositories.user_preferences import UserPreferencesRepository
from app.services.user_preferences import (
    DEFAULT_PREFERENCES,
    UserPreferencesService,
)


@pytest.fixture
def preferences_environment(tmp_path: Path):
    """Provide an isolated SQLite database with two users."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'preferences.db'}")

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
        session.commit()

        first_user_id = first_user.id
        second_user_id = second_user.id

    yield engine, first_user_id, second_user_id

    engine.dispose()


def make_service(session: Session) -> UserPreferencesService:
    return UserPreferencesService(
        session=session,
        repository=UserPreferencesRepository(session),
    )


def test_missing_preferences_return_defaults_without_creating_row(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        result = service.get_preferences(user_id=user_id)

        assert result == DEFAULT_PREFERENCES
        assert result.appearance == AppearancePreference.DARK
        assert result.language == LanguagePreference.ENGLISH
        assert result.distance_unit == DistanceUnit.KILOMETERS
        assert result.country_counting_system == CountryCountingSystem.UN_195

        assert session.get(UserPreferences, user_id) is None


def test_first_patch_creates_preferences(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        result = service.update_preferences(
            user_id=user_id,
            changes={"appearance": "light"},
        )

        assert result.appearance == AppearancePreference.LIGHT
        assert result.language == LanguagePreference.ENGLISH
        assert result.distance_unit == DistanceUnit.KILOMETERS
        assert result.country_counting_system == CountryCountingSystem.UN_195

        persisted = session.get(UserPreferences, user_id)

        assert persisted is not None
        assert persisted.appearance == AppearancePreference.LIGHT
        assert persisted.country_counting_system == CountryCountingSystem.UN_195


def test_partial_patch_preserves_omitted_fields(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        service.update_preferences(
            user_id=user_id,
            changes={
                "appearance": "light",
                "distance_unit": "mi",
                "country_counting_system": "un197",
            },
        )

        result = service.update_preferences(
            user_id=user_id,
            changes={"appearance": "system"},
        )

        assert result.appearance == AppearancePreference.SYSTEM
        assert result.language == LanguagePreference.ENGLISH
        assert result.distance_unit == DistanceUnit.MILES
        assert result.country_counting_system == CountryCountingSystem.UN_197


def test_empty_patch_does_not_create_preferences(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        result = service.update_preferences(
            user_id=user_id,
            changes={},
        )

        assert result == DEFAULT_PREFERENCES
        assert session.get(UserPreferences, user_id) is None


def test_repeated_patch_does_not_create_duplicate_rows(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        service.update_preferences(
            user_id=user_id,
            changes={"appearance": "light"},
        )

        service.update_preferences(
            user_id=user_id,
            changes={"appearance": "light"},
        )

        count = session.scalar(
            select(func.count())
            .select_from(UserPreferences)
            .where(UserPreferences.user_id == user_id)
        )

        assert count == 1


def test_preferences_are_isolated_between_users(
    preferences_environment,
) -> None:
    engine, first_user_id, second_user_id = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        service.update_preferences(
            user_id=first_user_id,
            changes={
                "appearance": "light",
                "distance_unit": "mi",
            },
        )

        first = service.get_preferences(user_id=first_user_id)
        second = service.get_preferences(user_id=second_user_id)

        assert first.appearance == AppearancePreference.LIGHT
        assert first.distance_unit == DistanceUnit.MILES

        assert second == DEFAULT_PREFERENCES


def test_preferences_survive_new_database_session(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        make_service(session).update_preferences(
            user_id=user_id,
            changes={
                "appearance": "system",
                "distance_unit": "mi",
            },
        )

    with Session(engine) as session:
        result = make_service(session).get_preferences(user_id=user_id)

        assert result.appearance == AppearancePreference.SYSTEM
        assert result.distance_unit == DistanceUnit.MILES


def test_deleting_user_cascades_to_preferences(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        service.update_preferences(
            user_id=user_id,
            changes={"appearance": "light"},
        )

        user = session.get(User, user_id)

        assert user is not None

        session.delete(user)
        session.commit()

        session.expire_all()

        assert session.get(UserPreferences, user_id) is None


def test_concurrent_first_patches_preserve_different_fields(
    preferences_environment,
) -> None:
    engine, user_id, _ = preferences_environment

    barrier = Barrier(2)

    def update(changes: dict[str, str]) -> None:
        with Session(engine) as session:
            service = make_service(session)

            barrier.wait(timeout=10)

            service.update_preferences(
                user_id=user_id,
                changes=changes,
            )

    with ThreadPoolExecutor(max_workers=2) as executor:
        first = executor.submit(
            update,
            {"appearance": "light"},
        )

        second = executor.submit(
            update,
            {"distance_unit": "mi"},
        )

        first.result(timeout=15)
        second.result(timeout=15)

    with Session(engine) as session:
        result = make_service(session).get_preferences(user_id=user_id)

        assert result.appearance == AppearancePreference.LIGHT
        assert result.distance_unit == DistanceUnit.MILES

        count = session.scalar(
            select(func.count())
            .select_from(UserPreferences)
            .where(UserPreferences.user_id == user_id)
        )

        assert count == 1


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("un195", CountryCountingSystem.UN_195),
        ("un197", CountryCountingSystem.UN_197),
        ("all_territories", CountryCountingSystem.ALL_TERRITORIES),
    ],
)
def test_country_counting_system_can_be_updated(
    preferences_environment,
    value: str,
    expected: CountryCountingSystem,
) -> None:
    engine, user_id, _ = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        result = service.update_preferences(
            user_id=user_id,
            changes={"country_counting_system": value},
        )

        assert result.country_counting_system == expected
        assert result.appearance == AppearancePreference.DARK
        assert result.language == LanguagePreference.ENGLISH
        assert result.distance_unit == DistanceUnit.KILOMETERS


def test_country_counting_system_is_user_specific(
    preferences_environment,
) -> None:
    engine, first_user_id, second_user_id = preferences_environment

    with Session(engine) as session:
        service = make_service(session)

        service.update_preferences(
            user_id=first_user_id,
            changes={"country_counting_system": "all_territories"},
        )

        first = service.get_preferences(user_id=first_user_id)
        second = service.get_preferences(user_id=second_user_id)

        assert first.country_counting_system == CountryCountingSystem.ALL_TERRITORIES
        assert second.country_counting_system == CountryCountingSystem.UN_195
