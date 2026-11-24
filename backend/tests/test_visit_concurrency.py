"""SQLite concurrency tests for associated country and city visits."""

from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from pathlib import Path
from threading import Event
from uuid import UUID
from fastapi import HTTPException

from app.api.city_visits import _create_city_visit_in_transaction
from app.repositories.country_visits import CountryVisitRepository
from app.schemas.city_visits import CityVisitCreate
import pytest
from sqlalchemy import Engine, select
from sqlalchemy.orm import Session

from app.db.base import Base
from app.db.session import create_database_engine
from app.db.write_transactions import sqlite_write_session
from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit
from app.models.user import User
from app.repositories.city_visits import CityVisitRepository
from app.schemas.country_visits import CountryVisitUpdate
from app.services.country_visit_writes import (
    InvalidCountryVisitUpdate,
    update_country_visit_record,
)


LISBON_ID = 2267057


@pytest.fixture
def database_engine(
    tmp_path: Path,
) -> Generator[Engine, None, None]:
    """Use a file-backed SQLite database with independent connections."""

    engine = create_database_engine(f"sqlite:///{tmp_path / 'visit_concurrency.db'}")

    Base.metadata.create_all(engine)

    yield engine

    engine.dispose()


@pytest.fixture
def visit_ids(
    database_engine: Engine,
) -> tuple[UUID, UUID, UUID]:
    """Create an owned country visit with an associated city visit."""

    with Session(database_engine) as session:
        session.add(
            Country(
                code="PT",
                name="Portugal",
                alpha3_code="PRT",
                continent="EU",
            )
        )
        session.flush()

        session.add(
            City(
                id=LISBON_ID,
                country_code="PT",
                name="Lisbon",
                ascii_name="Lisbon",
                latitude=38.71667,
                longitude=-9.13333,
                population=517802,
                feature_code="PPLC",
            )
        )

        user = User(
            username="visit_concurrency_user",
            display_name="Concurrency User",
            password_hash="test-hash",
        )

        session.add(user)
        session.flush()

        country_visit = CountryVisit(
            user_id=user.id,
            country_code="PT",
            started_on=date(2025, 6, 10),
            started_on_precision="day",
            ended_on=date(2025, 6, 20),
            ended_on_precision="day",
        )

        session.add(country_visit)
        session.flush()

        city_visit = CityVisit(
            user_id=user.id,
            city_id=LISBON_ID,
            country_visit_id=country_visit.id,
            started_on=date(2025, 6, 12),
            started_on_precision="day",
            ended_on=date(2025, 6, 15),
            ended_on_precision="day",
        )

        session.add(city_visit)
        session.commit()

        return user.id, country_visit.id, city_visit.id


def test_country_update_rechecks_concurrent_city_change(
    database_engine: Engine,
    visit_ids: tuple[UUID, UUID, UUID],
) -> None:
    """A country update must validate city dates after a competing write."""

    user_id, country_visit_id, city_visit_id = visit_ids

    second_writer_started = Event()

    def second_writer() -> None:
        second_writer_started.set()

        update_country_visit_record(
            engine=database_engine,
            user_id=user_id,
            visit_id=country_visit_id,
            payload=CountryVisitUpdate(
                ended_on=date(2025, 6, 16),
            ),
        )

    with ThreadPoolExecutor(max_workers=2) as executor:
        # The first writer acquires SQLite's write lock.
        with sqlite_write_session(database_engine) as session:
            repository = CityVisitRepository(session)

            city_visit = repository.get_for_user(
                visit_id=city_visit_id,
                user_id=user_id,
            )

            assert city_visit is not None

            # Extend Lisbon until June 18.
            repository.update(
                visit=city_visit,
                city_id=city_visit.city_id,
                country_visit_id=country_visit_id,
                started_on=city_visit.started_on,
                started_on_precision=city_visit.started_on_precision,
                ended_on=date(2025, 6, 18),
                ended_on_precision=city_visit.ended_on_precision,
                commit=False,
            )

            # Start a competing country update while
            # the first transaction is still open.
            future = executor.submit(second_writer)

            assert second_writer_started.wait(timeout=10)

        # The city update is now committed.
        #
        # The country update must re-read the latest city
        # dates and reject an incompatible final state.
        with pytest.raises(InvalidCountryVisitUpdate):
            future.result(timeout=10)

    # Verify the final persisted state using a fresh session.
    with Session(database_engine) as session:
        saved_country = session.scalar(
            select(CountryVisit).where(
                CountryVisit.id == country_visit_id,
                CountryVisit.user_id == user_id,
            )
        )

        saved_city = session.scalar(
            select(CityVisit).where(
                CityVisit.id == city_visit_id,
                CityVisit.user_id == user_id,
            )
        )

        assert saved_country is not None
        assert saved_city is not None

        assert saved_country.ended_on == date(2025, 6, 20)
        assert saved_city.ended_on == date(2025, 6, 18)
        assert saved_city.country_visit_id == country_visit_id


def test_city_creation_rechecks_concurrent_country_change(
    database_engine: Engine,
    visit_ids: tuple[UUID, UUID, UUID],
) -> None:
    """A city creation must use country dates committed by a competing writer."""

    user_id, country_visit_id, existing_city_visit_id = visit_ids

    second_writer_started = Event()

    def second_writer() -> None:
        """Attempt to create a city visit after the country changes."""

        second_writer_started.set()

        payload = CityVisitCreate.model_validate(
            {
                "city_id": LISBON_ID,
                "country_visit_id": str(country_visit_id),
                "started_on": "2025-06-17",
                "ended_on": "2025-06-18",
            }
        )

        with sqlite_write_session(database_engine) as session:
            _create_city_visit_in_transaction(
                payload=payload,
                user_id=user_id,
                session=session,
            )

    with ThreadPoolExecutor(max_workers=2) as executor:
        # -----------------------------------------------------
        # 1. First writer acquires SQLite's write lock.
        # -----------------------------------------------------

        with sqlite_write_session(database_engine) as session:
            repository = CountryVisitRepository(session)

            country_visit = repository.get_for_user(
                visit_id=country_visit_id,
                user_id=user_id,
            )

            assert country_visit is not None

            # This change is compatible with the existing city visit,
            # which ends on June 15.
            repository.update(
                visit=country_visit,
                country_code=country_visit.country_code,
                started_on=country_visit.started_on,
                started_on_precision=country_visit.started_on_precision,
                ended_on=date(2025, 6, 16),
                ended_on_precision=country_visit.ended_on_precision,
                commit=False,
            )

            # -------------------------------------------------
            # 2. Start the competing city creation.
            # -------------------------------------------------

            future = executor.submit(second_writer)

            assert second_writer_started.wait(timeout=10)

        # -----------------------------------------------------
        # 3. Country update is now committed.
        # -----------------------------------------------------

        # The competing city request must evaluate the newer dates.
        # Without confirmation, it must request an expansion.

        with pytest.raises(HTTPException) as exc:
            future.result(timeout=10)

    # ---------------------------------------------------------
    # 4. Verify the API conflict semantics.
    # ---------------------------------------------------------

    assert exc.value.status_code == 409

    assert isinstance(exc.value.detail, dict)

    assert exc.value.detail["code"] == "COUNTRY_VISIT_DATE_EXPANSION_REQUIRED"

    assert exc.value.detail["country_visit_id"] == str(country_visit_id)

    assert exc.value.detail["current"]["ended_on"] == "2025-06-16"

    assert exc.value.detail["proposed"]["ended_on"] == "2025-06-18"

    # ---------------------------------------------------------
    # 5. Verify the final persisted state.
    # ---------------------------------------------------------

    with Session(database_engine) as session:
        saved_country = session.get(
            CountryVisit,
            country_visit_id,
        )

        saved_cities = list(
            session.scalars(
                select(CityVisit).where(
                    CityVisit.user_id == user_id,
                    CityVisit.country_visit_id == country_visit_id,
                )
            ).all()
        )

        assert saved_country is not None

        # The country update was committed.
        assert saved_country.ended_on == date(2025, 6, 16)

        # The existing association remains valid.
        assert len(saved_cities) == 1

        assert saved_cities[0].id == existing_city_visit_id

        assert saved_cities[0].ended_on == date(2025, 6, 15)
