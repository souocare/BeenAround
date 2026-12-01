"""Database access for native personal data imports."""

from collections.abc import Iterable
from itertools import batched

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.airline import Airline
from app.models.airport import Airport
from app.models.city import City
from app.models.country import Country


QUERY_BATCH_SIZE = 500


class PersonalImportRepository:
    """Provide database access for personal import operations."""

    def __init__(self, session: Session) -> None:
        self.session = session

    def get_countries(
        self,
        codes: Iterable[str],
    ) -> dict[str, Country]:
        """Load countries by their shared catalog identities."""

        countries: dict[str, Country] = {}

        for batch in batched(set(codes), QUERY_BATCH_SIZE):
            records = self.session.scalars(
                select(Country).where(
                    Country.code.in_(batch),
                )
            )

            countries.update((record.code, record) for record in records)

        return countries

    def get_cities(
        self,
        ids: Iterable[int],
    ) -> dict[int, City]:
        """Load cities by their GeoNames identities."""

        cities: dict[int, City] = {}

        for batch in batched(set(ids), QUERY_BATCH_SIZE):
            records = self.session.scalars(
                select(City).where(
                    City.id.in_(batch),
                )
            )

            cities.update((record.id, record) for record in records)

        return cities

    def get_airports(
        self,
        ids: Iterable[int],
    ) -> dict[int, Airport]:
        """Load airports by their OurAirports identities."""

        airports: dict[int, Airport] = {}

        for batch in batched(set(ids), QUERY_BATCH_SIZE):
            records = self.session.scalars(
                select(Airport).where(
                    Airport.id.in_(batch),
                )
            )

            airports.update((record.id, record) for record in records)

        return airports

    def get_airlines_by_source_keys(
        self,
        source_keys: Iterable[str],
    ) -> dict[str, Airline]:
        """Load airlines by their stable-within-source identities."""

        airlines: dict[str, Airline] = {}

        for batch in batched(set(source_keys), QUERY_BATCH_SIZE):
            records = self.session.scalars(
                select(Airline).where(
                    Airline.source_key.in_(batch),
                )
            )

            for record in records:
                if record.source_key is not None:
                    airlines[record.source_key] = record

        return airlines

    def get_airline_candidates(
        self,
        *,
        iata_codes: Iterable[str],
        icao_codes: Iterable[str],
    ) -> list[Airline]:
        """Load potential airline matches using indexed aviation codes."""

        candidates: dict[int, Airline] = {}

        for batch in batched(set(iata_codes), QUERY_BATCH_SIZE):
            records = self.session.scalars(
                select(Airline).where(
                    Airline.iata_code.in_(batch),
                )
            )

            candidates.update((record.id, record) for record in records)

        for batch in batched(set(icao_codes), QUERY_BATCH_SIZE):
            records = self.session.scalars(
                select(Airline).where(
                    Airline.icao_code.in_(batch),
                )
            )

            candidates.update((record.id, record) for record in records)

        return list(candidates.values())
