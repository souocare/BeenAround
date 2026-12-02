"""Initialize empty shared reference catalogs after database migrations."""

import argparse
import json
import os
from importlib.resources import as_file, files
from pathlib import Path

from sqlalchemy import Engine, select

from app.core.config import get_settings
from app.db.session import create_database_engine
from app.models.country import Country
from scripts.aviation.import_snapshots import (
    initialize_airlines,
    initialize_airports,
)
from scripts.geography.import_cities import import_cities


def initialize_catalogs(
    *,
    engine: Engine,
    aviation_catalog_dir: Path,
) -> dict[str, dict[str, int | str]]:
    with engine.connect() as connection:
        country = connection.scalar(select(Country.code).limit(1))

        if country is None:
            raise RuntimeError("Country catalog is empty. Run database migrations first.")

    city_resource = files("app.data").joinpath("cities1000.csv.zip")

    with as_file(city_resource) as city_catalog_path:
        cities = import_cities(
            engine=engine,
            catalog_path=city_catalog_path,
            only_if_empty=True,
        )

    airports = initialize_airports(
        engine=engine,
        catalog_path=aviation_catalog_dir / "airports.json.zip",
    )

    airlines = initialize_airlines(
        engine=engine,
        catalog_path=aviation_catalog_dir / "airlines.json.zip",
    )

    return {
        "countries": {
            "status": "available",
        },
        "cities": {
            "status": "initialized" if cities.inserted else "skipped",
            "inserted": cities.inserted,
        },
        "airports": {
            "status": "initialized" if airports else "skipped",
            "inserted": airports,
        },
        "airlines": {
            "status": "initialized" if airlines else "skipped",
            "inserted": airlines,
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Initialize BeenAround reference catalogs.")

    parser.add_argument(
        "--aviation-catalog-dir",
        type=Path,
        default=Path(
            os.environ.get(
                "BEENAROUND_AVIATION_CATALOG_DIR",
                "data/catalogs",
            )
        ),
    )

    args = parser.parse_args()

    engine = create_database_engine(get_settings().database_url)

    try:
        report = initialize_catalogs(
            engine=engine,
            aviation_catalog_dir=args.aviation_catalog_dir,
        )
    finally:
        engine.dispose()

    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
