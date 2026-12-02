"""Initialize shared aviation catalogs from normalized JSON snapshots."""

import json
import math
import zipfile
from pathlib import Path
from typing import Any

from sqlalchemy import Engine, String, Table, insert, select

from app.models.airline import Airline
from app.models.airport import Airport

BATCH_SIZE = 1000


def _validate_record(
    record: Any,
    *,
    table: Table,
) -> dict:
    if not isinstance(record, dict):
        raise ValueError("Catalog record must be an object.")

    expected_fields = {column.name for column in table.columns}

    if set(record) != expected_fields:
        raise ValueError("Unexpected catalog record fields.")

    if type(record["id"]) is not int or record["id"] <= 0:
        raise ValueError("Invalid catalog record ID.")

    for column in table.columns:
        value = record[column.name]

        if value is None:
            if not column.nullable:
                raise ValueError(f"Missing required field: {column.name}")

            continue

        if isinstance(column.type, String):
            if not isinstance(value, str):
                raise ValueError(f"Invalid text field: {column.name}")

            if not value.strip():
                raise ValueError(f"Empty text field: {column.name}")

            if column.type.length and len(value) > column.type.length:
                raise ValueError(f"Text field too long: {column.name}")

    return record


def _validate_airport(record: Any) -> dict:
    record = _validate_record(
        record,
        table=Airport.__table__,
    )

    latitude = record["latitude"]
    longitude = record["longitude"]

    if (latitude is None) != (longitude is None):
        raise ValueError("Airport coordinates must be provided together.")

    for field, value, limit in (
        ("latitude", latitude, 90),
        ("longitude", longitude, 180),
    ):
        if value is None:
            continue

        if (
            type(value) not in (int, float)
            or not math.isfinite(value)
            or not -limit <= value <= limit
        ):
            raise ValueError(f"Invalid airport {field}.")

    if type(record["scheduled_service"]) is not bool:
        raise ValueError("Invalid scheduled service value.")

    for field in ("country_code", "source_country_code"):
        value = record[field]

        if value is not None and len(value) != 2:
            raise ValueError(f"Invalid airport {field}.")

    return record


def _validate_airline(record: Any) -> dict:
    record = _validate_record(
        record,
        table=Airline.__table__,
    )

    for field, length in (
        ("iata_code", 2),
        ("icao_code", 3),
    ):
        value = record[field]

        if value is not None and len(value) != length:
            raise ValueError(f"Invalid airline {field}.")

    return record


def _import_snapshot(
    *,
    engine: Engine,
    table: Table,
    catalog_path: Path,
    member_name: str,
) -> int:
    with engine.begin() as connection:
        connection.exec_driver_sql("BEGIN IMMEDIATE")

        existing = connection.scalar(select(table.c.id).limit(1))

        if existing is not None:
            return 0

        with zipfile.ZipFile(catalog_path) as archive:
            with archive.open(member_name) as raw_file:
                records = json.load(raw_file)

        if not isinstance(records, list) or not records:
            raise ValueError(f"Invalid or empty catalog: {member_name}")

        validator = _validate_airport if table is Airport.__table__ else _validate_airline

        batch = []
        seen_ids: set[int] = set()
        processed = 0

        for position, raw_record in enumerate(records, start=1):
            try:
                record = validator(raw_record)

                if record["id"] in seen_ids:
                    raise ValueError("Duplicate catalog record ID.")

                seen_ids.add(record["id"])

            except ValueError as exc:
                raise ValueError(f"Invalid record {position} in {member_name}: {exc}") from exc

            batch.append(record)

            if len(batch) >= BATCH_SIZE:
                connection.execute(insert(table), batch)

                processed += len(batch)
                batch.clear()

        if batch:
            connection.execute(insert(table), batch)
            processed += len(batch)

    return processed


def initialize_airports(
    *,
    engine: Engine,
    catalog_path: Path,
) -> int:
    """Populate an empty airport catalog without updating existing records."""

    return _import_snapshot(
        engine=engine,
        table=Airport.__table__,
        catalog_path=catalog_path,
        member_name="airports.json",
    )


def initialize_airlines(
    *,
    engine: Engine,
    catalog_path: Path,
) -> int:
    """Populate an empty airline catalog without updating existing records."""

    return _import_snapshot(
        engine=engine,
        table=Airline.__table__,
        catalog_path=catalog_path,
        member_name="airlines.json",
    )
