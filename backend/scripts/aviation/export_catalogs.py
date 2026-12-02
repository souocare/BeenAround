"""Export normalized aviation reference catalogs from a local database."""

import argparse
import json
import sqlite3
import zipfile
from pathlib import Path

AIRPORT_QUERY = """
SELECT
    id,
    ident,
    iata_code,
    icao_code,
    name,
    municipality,
    country_code,
    latitude,
    longitude,
    timezone_id,
    type,
    scheduled_service,
    source_country_code
FROM airports
ORDER BY id
"""

AIRLINE_QUERY = """
SELECT
    id,
    name,
    iata_code,
    icao_code,
    callsign,
    country_name,
    source_key
FROM airlines
ORDER BY id
"""


def write_catalog(
    *,
    output: Path,
    member_name: str,
    records: list[dict],
) -> None:
    """Write a deterministic compressed JSON catalog."""

    if not records:
        raise ValueError(f"Cannot export an empty catalog: {member_name}")

    payload = json.dumps(
        records,
        ensure_ascii=False,
        allow_nan=False,
        separators=(",", ":"),
    ).encode("utf-8")

    output.parent.mkdir(parents=True, exist_ok=True)

    temporary_path = output.with_suffix(output.suffix + ".tmp")

    try:
        with zipfile.ZipFile(
            temporary_path,
            mode="w",
        ) as archive:
            info = zipfile.ZipInfo(
                filename=member_name,
                date_time=(1980, 1, 1, 0, 0, 0),
            )

            archive.writestr(
                info,
                payload,
                compress_type=zipfile.ZIP_DEFLATED,
                compresslevel=9,
            )

        temporary_path.replace(output)
    finally:
        temporary_path.unlink(missing_ok=True)


def export_catalogs(
    *,
    database: Path,
    output_dir: Path,
) -> None:
    """Export shared aviation records without modifying the source database."""

    database_uri = f"{database.resolve().as_uri()}?mode=ro"

    connection = sqlite3.connect(
        database_uri,
        uri=True,
    )

    connection.row_factory = sqlite3.Row

    try:
        connection.execute("BEGIN")

        airports = [dict(row) for row in connection.execute(AIRPORT_QUERY)]

        airlines = [dict(row) for row in connection.execute(AIRLINE_QUERY)]
    finally:
        connection.close()

    for airport in airports:
        airport["scheduled_service"] = bool(airport["scheduled_service"])

    write_catalog(
        output=output_dir / "airports.json.zip",
        member_name="airports.json",
        records=airports,
    )

    write_catalog(
        output=output_dir / "airlines.json.zip",
        member_name="airlines.json",
        records=airlines,
    )

    print(
        json.dumps(
            {
                "airports": len(airports),
                "airlines": len(airlines),
            },
            indent=2,
        )
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Export normalized aviation reference catalogs.")

    parser.add_argument(
        "--database",
        type=Path,
        required=True,
    )

    parser.add_argument(
        "--output-dir",
        type=Path,
        required=True,
    )

    args = parser.parse_args()

    export_catalogs(
        database=args.database,
        output_dir=args.output_dir,
    )


if __name__ == "__main__":
    main()
