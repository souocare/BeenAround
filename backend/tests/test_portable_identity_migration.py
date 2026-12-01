"""Regression tests for portable personal record identities."""

from pathlib import Path
from uuid import uuid4

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import inspect, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.session import create_database_engine
from app.models.country_visit import CountryVisit


PREVIOUS_REVISION = "a779c6655743"
PORTABLE_IDENTITY_REVISION = "c8f21e7b4a63"

PERSONAL_TABLES = (
    "country_visits",
    "city_visits",
    "flights",
    "trips",
    "residences",
    "wishlist_entries",
)

ASSOCIATION_TABLES = (
    "trip_country_visits",
    "trip_city_visits",
    "trip_flights",
)


@pytest.fixture
def migration_environment(tmp_path: Path, monkeypatch):
    """Provide an isolated SQLite database managed by Alembic."""

    database_path = tmp_path / "portable_identity_migration.db"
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

    engine = create_database_engine(database_url)

    try:
        yield config, engine

    finally:
        engine.dispose()
        get_settings.cache_clear()


def _seed_users_and_catalog(connection) -> tuple[str, str]:
    """Create the shared references required by personal records."""

    first_user_id = uuid4().hex
    second_user_id = uuid4().hex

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
                'test-password-hash',
                1,
                0
            )
            """
        ),
        [
            {
                "id": first_user_id,
                "username": "traveler-one",
                "email": "one@example.test",
                "display_name": "Traveler One",
            },
            {
                "id": second_user_id,
                "username": "traveler-two",
                "email": "two@example.test",
                "display_name": "Traveler Two",
            },
        ],
    )

    connection.execute(
        text(
            """
            INSERT INTO countries (
                code,
                name,
                alpha3_code,
                continent
            )
            VALUES (
                'PT',
                'Portugal',
                'PRT',
                'Europe'
            )
            ON CONFLICT(code) DO NOTHING
            """
        )
    )

    connection.execute(
        text(
            """
            INSERT INTO cities (
                id,
                country_code,
                name,
                ascii_name,
                latitude,
                longitude,
                population,
                feature_code
            )
            VALUES (
                2267057,
                'PT',
                'Lisbon',
                'Lisbon',
                38.7223,
                -9.1393,
                500000,
                'PPLC'
            )
            ON CONFLICT(id) DO NOTHING
            """
        )
    )

    connection.execute(
        text(
            """
            INSERT INTO airports (
                id,
                ident,
                name,
                country_code,
                type,
                scheduled_service
            )
            VALUES (
                :id,
                :ident,
                :name,
                'PT',
                'large_airport',
                1
            )
            """
        ),
        [
            {
                "id": 900000001,
                "ident": "TEST1",
                "name": "Test Departure Airport",
            },
            {
                "id": 900000002,
                "ident": "TEST2",
                "name": "Test Arrival Airport",
            },
        ],
    )

    return first_user_id, second_user_id


def _seed_personal_records(connection, user_id: str) -> None:
    """Populate every portable record type and its associations."""

    country_visit_id = uuid4().hex
    city_visit_id = uuid4().hex
    flight_id = uuid4().hex
    trip_id = uuid4().hex
    residence_id = uuid4().hex
    wishlist_id = uuid4().hex

    connection.execute(
        text(
            """
            INSERT INTO country_visits (
                id,
                user_id,
                country_code,
                started_on,
                ended_on,
                started_on_precision,
                ended_on_precision
            )
            VALUES (
                :id,
                :user_id,
                'PT',
                '2024-06-01',
                '2024-06-10',
                'day',
                'day'
            )
            """
        ),
        {
            "id": country_visit_id,
            "user_id": user_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO city_visits (
                id,
                user_id,
                city_id,
                country_visit_id,
                started_on,
                ended_on,
                started_on_precision,
                ended_on_precision
            )
            VALUES (
                :id,
                :user_id,
                2267057,
                :country_visit_id,
                '2024-06-02',
                '2024-06-05',
                'day',
                'day'
            )
            """
        ),
        {
            "id": city_visit_id,
            "user_id": user_id,
            "country_visit_id": country_visit_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO flights (
                id,
                user_id,
                departure_airport_id,
                arrival_airport_id,
                departure_on,
                status
            )
            VALUES (
                :id,
                :user_id,
                900000001,
                900000002,
                '2024-06-01',
                'flown'
            )
            """
        ),
        {
            "id": flight_id,
            "user_id": user_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO trips (
                id,
                user_id,
                name,
                started_on,
                ended_on,
                started_on_precision,
                ended_on_precision
            )
            VALUES (
                :id,
                :user_id,
                'Portugal Trip',
                '2024-06-01',
                '2024-06-10',
                'day',
                'day'
            )
            """
        ),
        {
            "id": trip_id,
            "user_id": user_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO residences (
                id,
                user_id,
                country_code,
                city_id,
                started_on,
                ended_on,
                started_on_precision,
                ended_on_precision,
                note
            )
            VALUES (
                :id,
                :user_id,
                'PT',
                2267057,
                '2020-01-01',
                '2021-01-01',
                'day',
                'day',
                'Historical residence'
            )
            """
        ),
        {
            "id": residence_id,
            "user_id": user_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO wishlist_entries (
                id,
                user_id,
                city_id,
                note
            )
            VALUES (
                :id,
                :user_id,
                2267057,
                'Visit again'
            )
            """
        ),
        {
            "id": wishlist_id,
            "user_id": user_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO trip_country_visits (
                trip_id,
                country_visit_id
            )
            VALUES (:trip_id, :record_id)
            """
        ),
        {
            "trip_id": trip_id,
            "record_id": country_visit_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO trip_city_visits (
                trip_id,
                city_visit_id
            )
            VALUES (:trip_id, :record_id)
            """
        ),
        {
            "trip_id": trip_id,
            "record_id": city_visit_id,
        },
    )

    connection.execute(
        text(
            """
            INSERT INTO trip_flights (
                trip_id,
                flight_id
            )
            VALUES (:trip_id, :record_id)
            """
        ),
        {
            "trip_id": trip_id,
            "record_id": flight_id,
        },
    )


def _snapshot_records(connection) -> dict:
    """Capture original records independently of portable identity."""

    snapshot = {}

    for table in PERSONAL_TABLES:
        rows = connection.execute(text(f"SELECT * FROM {table} ORDER BY id")).mappings()

        snapshot[table] = [
            {key: value for key, value in row.items() if key != "portable_id"} for row in rows
        ]

    for table in ASSOCIATION_TABLES:
        rows = connection.execute(text(f"SELECT * FROM {table} ORDER BY 1, 2")).mappings()

        snapshot[table] = [dict(row) for row in rows]

    return snapshot


def test_upgrade_preserves_records_and_relationships(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, PREVIOUS_REVISION)

    with engine.begin() as connection:
        user_id, _ = _seed_users_and_catalog(connection)

        _seed_personal_records(connection, user_id)

        before = _snapshot_records(connection)

    command.upgrade(config, PORTABLE_IDENTITY_REVISION)

    inspector = inspect(engine)

    with engine.connect() as connection:
        assert _snapshot_records(connection) == before

        for table in PERSONAL_TABLES:
            columns = {column["name"]: column for column in inspector.get_columns(table)}

            assert columns["portable_id"]["nullable"] is False

            constraints = inspector.get_unique_constraints(table)

            assert any(
                constraint["name"] == f"uq_{table}_user_portable_id"
                and constraint["column_names"]
                == [
                    "user_id",
                    "portable_id",
                ]
                for constraint in constraints
            )

            rows = connection.execute(
                text(
                    f"""
                    SELECT id, portable_id
                    FROM {table}
                    """
                )
            ).all()

            assert len(rows) == 1
            assert rows[0].id == rows[0].portable_id

        assert connection.execute(text("PRAGMA foreign_key_check")).all() == []


def test_portable_identity_defaults_and_ownership_scope(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, PORTABLE_IDENTITY_REVISION)

    with engine.begin() as connection:
        first_user_id, second_user_id = _seed_users_and_catalog(connection)

    from datetime import date
    from uuid import UUID

    def create_visit(
        user_id: str,
        **identity,
    ) -> CountryVisit:
        return CountryVisit(
            user_id=UUID(user_id),
            country_code="PT",
            started_on=date(2024, 6, 1),
            ended_on=date(2024, 6, 10),
            started_on_precision="day",
            ended_on_precision="day",
            **identity,
        )

    with Session(engine) as session:
        original = create_visit(first_user_id)

        session.add(original)
        session.flush()

        assert original.id is not None
        assert original.portable_id == original.id

        original_id = original.id
        portable_id = original.portable_id

        imported = create_visit(
            second_user_id,
            portable_id=portable_id,
        )

        session.add(imported)
        session.flush()

        assert imported.id != original_id
        assert imported.portable_id == portable_id

        session.commit()

    with Session(engine) as session:
        duplicate = create_visit(
            first_user_id,
            portable_id=portable_id,
        )

        session.add(duplicate)

        with pytest.raises(IntegrityError):
            session.flush()

        session.rollback()


def test_downgrade_preserves_original_records(
    migration_environment,
) -> None:
    config, engine = migration_environment

    command.upgrade(config, PREVIOUS_REVISION)

    with engine.begin() as connection:
        user_id, _ = _seed_users_and_catalog(connection)

        _seed_personal_records(connection, user_id)

        before = _snapshot_records(connection)

    command.upgrade(config, PORTABLE_IDENTITY_REVISION)

    command.downgrade(config, PREVIOUS_REVISION)

    inspector = inspect(engine)

    for table in PERSONAL_TABLES:
        columns = {column["name"] for column in inspector.get_columns(table)}

        assert "portable_id" not in columns

    with engine.connect() as connection:
        assert _snapshot_records(connection) == before

        assert connection.execute(text("PRAGMA foreign_key_check")).all() == []
