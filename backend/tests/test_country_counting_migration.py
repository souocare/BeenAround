"""Migration tests for the country counting preference."""

from pathlib import Path

from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, text
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.user import User


BACKEND_ROOT = Path(__file__).resolve().parents[1]

PREVIOUS_REVISION = "cce104715acd"


def test_migration_preserves_existing_preferences(
    tmp_path: Path,
    monkeypatch,
) -> None:
    """Existing preferences survive the country counting migration."""

    database_path = tmp_path / "country_counting_migration.db"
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
        # Create the schema exactly as it existed after M9.4.
        command.upgrade(config, PREVIOUS_REVISION)

        engine = create_engine(database_url)

        try:
            with Session(engine) as session:
                user = User(
                    username="migrationuser",
                    display_name="Migration User",
                    password_hash="test-hash",
                )

                session.add(user)
                session.flush()

                user_id = user.id

                # Raw SQL is deliberate: the old schema does not yet
                # contain country_counting_system.
                session.execute(
                    text(
                        """
                        INSERT INTO user_preferences (
                            user_id,
                            appearance,
                            language,
                            distance_unit
                        )
                        VALUES (
                            :user_id,
                            :appearance,
                            :language,
                            :distance_unit
                        )
                        """
                    ),
                    {
                        "user_id": user_id.hex,
                        "appearance": "light",
                        "language": "en",
                        "distance_unit": "mi",
                    },
                )

                session.commit()

            # Upgrade the existing installation to the new schema.
            command.upgrade(config, "head")

            with engine.connect() as connection:
                row = connection.execute(
                    text(
                        """
                        SELECT
                            appearance,
                            language,
                            distance_unit,
                            country_counting_system
                        FROM user_preferences
                        WHERE user_id = :user_id
                        """
                    ),
                    {"user_id": user_id.hex},
                ).one()

                assert row.appearance == "light"
                assert row.language == "en"
                assert row.distance_unit == "mi"
                assert row.country_counting_system == "un195"

        finally:
            engine.dispose()

    finally:
        get_settings.cache_clear()
