"""Prepare isolated configuration and synthetic catalogs for Docker CI."""

import argparse
import secrets
import sys
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]

sys.path.insert(0, str(REPOSITORY_ROOT / "backend"))

from scripts.aviation.export_catalogs import write_catalog


AIRPORTS = [
    {
        "id": 1,
        "ident": "CI-PT-01",
        "iata_code": "XPT",
        "icao_code": None,
        "name": "CI Synthetic Portugal Airport",
        "municipality": "CI Portugal",
        "country_code": "PT",
        "latitude": 38.0,
        "longitude": -9.0,
        "timezone_id": "Europe/Lisbon",
        "type": "medium_airport",
        "scheduled_service": True,
        "source_country_code": "PT",
    },
    {
        "id": 2,
        "ident": "CI-ES-01",
        "iata_code": "XES",
        "icao_code": None,
        "name": "CI Synthetic Spain Airport",
        "municipality": "CI Spain",
        "country_code": "ES",
        "latitude": 40.0,
        "longitude": -3.0,
        "timezone_id": "Europe/Madrid",
        "type": "medium_airport",
        "scheduled_service": True,
        "source_country_code": "ES",
    },
]

AIRLINES = [
    {
        "id": 1,
        "name": "CI Synthetic Airline",
        "iata_code": "XZ",
        "icao_code": "XZZ",
        "callsign": "CI SYNTHETIC",
        "country_name": "Portugal",
        "source_key": "ci-synthetic-airline",
    },
]


def prepare_environment(output_dir: Path) -> None:
    output_dir = output_dir.resolve()

    # Refuse to reuse an existing directory or overwrite existing data.
    output_dir.mkdir(parents=True, exist_ok=False)

    data_dir = output_dir / "data"
    catalog_dir = output_dir / "catalogs"

    data_dir.mkdir()
    catalog_dir.mkdir()

    write_catalog(
        output=catalog_dir / "airports.json.zip",
        member_name="airports.json",
        records=AIRPORTS,
    )

    write_catalog(
        output=catalog_dir / "airlines.json.zip",
        member_name="airlines.json",
        records=AIRLINES,
    )

    env_path = output_dir / ".env"

    environment = {
        "BEENAROUND_APP_NAME": "BeenAround",
        "BEENAROUND_ENVIRONMENT": "development",
        "BEENAROUND_DEBUG": "false",
        "BEENAROUND_LOG_LEVEL": "info",
        "BEENAROUND_SECRET_KEY": secrets.token_urlsafe(48),
        "BEENAROUND_PUBLIC_URL": "http://127.0.0.1:18080",
        "BEENAROUND_CSRF_ALLOWED_ORIGINS": '["http://127.0.0.1:18080"]',
        "BEENAROUND_DATABASE_URL": "sqlite:////data/beenaround.db",
        "BEENAROUND_BIND_ADDRESS": "127.0.0.1",
        "BEENAROUND_WEB_PORT": "18080",
        "BEENAROUND_DATA_DIR": str(data_dir),
        "BEENAROUND_CATALOG_DIR": str(catalog_dir),
        "BEENAROUND_ENV_FILE": str(env_path),
    }

    with env_path.open("x", encoding="utf-8") as env_file:
        env_path.chmod(0o600)

        for key, value in environment.items():
            env_file.write(f"{key}={value}\n")

    print(f"Docker CI environment prepared: {output_dir}")
    print(f"Synthetic airports: {len(AIRPORTS)}")
    print(f"Synthetic airlines: {len(AIRLINES)}")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Prepare an isolated BeenAround Docker CI environment."
    )

    parser.add_argument(
        "--output-dir",
        type=Path,
        required=True,
        help="Path to a new, non-existing directory.",
    )

    args = parser.parse_args()

    prepare_environment(args.output_dir)


if __name__ == "__main__":
    main()