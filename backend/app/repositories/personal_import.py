"""Database access for native personal data imports."""

from collections.abc import Iterable
from itertools import batched

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.airline import Airline
from app.models.airport import Airport
from app.models.city import City
from app.models.country import Country
from typing import TypeVar
from uuid import UUID, uuid4

from app.models.city_visit import CityVisit
from app.models.country_visit import CountryVisit
from app.models.flight import Flight
from app.models.residence import Residence
from app.models.trip import Trip
from app.models.trip_city_visit import TripCityVisit
from app.models.trip_country_visit import TripCountryVisit
from app.models.trip_flight import TripFlight
from app.models.wishlist_entry import WishlistEntry
from app.repositories.user_continent_overrides import (
    UserContinentOverrideRepository,
)
from app.repositories.user_preferences import UserPreferencesRepository
from app.schemas.personal_export import ExportRecord
from app.services.personal_import_plan import PersonalImportPlan


QUERY_BATCH_SIZE = 500

PersonalRecord = CountryVisit | CityVisit | Flight | Trip | Residence | WishlistEntry

PersonalRecordType = TypeVar(
    "PersonalRecordType",
    bound=PersonalRecord,
)


class PersonalImportIntegrityError(Exception):
    """The import plan cannot be persisted consistently."""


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

    def _get_personal_identities(
        self,
        model: type[PersonalRecordType],
        *,
        user_id: UUID,
    ) -> dict[UUID, UUID]:
        """Map portable identities to ownership-scoped internal IDs."""

        statement = select(
            model.portable_id,
            model.id,
        ).where(
            model.user_id == user_id,
        )

        return {
            portable_id: internal_id for portable_id, internal_id in self.session.execute(statement)
        }

    @staticmethod
    def _resolve_internal_id(
        identities: dict[UUID, UUID],
        portable_id: UUID,
    ) -> UUID:
        """Resolve a portable identity within the importing user's data."""

        try:
            return identities[portable_id]
        except KeyError:
            raise PersonalImportIntegrityError("Missing personal import relationship.") from None

    def _insert_personal_record(
        self,
        model: type[PersonalRecordType],
        *,
        user_id: UUID,
        record: ExportRecord,
        overrides: dict | None = None,
    ) -> UUID:
        """Insert a personal record while preserving its portable identity."""

        internal_id = uuid4()

        values = record.model_dump(
            exclude={"id"},
        )

        if overrides is not None:
            values.update(overrides)

        instance = model(
            id=internal_id,
            portable_id=record.id,
            user_id=user_id,
            **values,
        )

        self.session.add(instance)

        return internal_id

    def persist_plan(
        self,
        *,
        user_id: UUID,
        plan: PersonalImportPlan,
    ) -> None:
        """Persist an approved import plan without committing.

        The caller owns the write transaction and must rebuild the
        plan inside that transaction before calling this method.
        """

        if not plan.can_import:
            raise PersonalImportIntegrityError("Cannot persist a conflicting import plan.")

        if not plan.has_changes:
            return

        country_visit_ids = self._get_personal_identities(
            CountryVisit,
            user_id=user_id,
        )

        city_visit_ids = self._get_personal_identities(
            CityVisit,
            user_id=user_id,
        )

        flight_ids = self._get_personal_identities(
            Flight,
            user_id=user_id,
        )

        trip_ids = self._get_personal_identities(
            Trip,
            user_id=user_id,
        )

        # Country visits must exist before linked city visits.
        for record in plan.country_visits.new:
            country_visit_ids[record.id] = self._insert_personal_record(
                CountryVisit,
                user_id=user_id,
                record=record,
            )

        self.session.flush()

        for record in plan.city_visits.new:
            country_visit_id = (
                self._resolve_internal_id(
                    country_visit_ids,
                    record.country_visit_id,
                )
                if record.country_visit_id is not None
                else None
            )

            city_visit_ids[record.id] = self._insert_personal_record(
                CityVisit,
                user_id=user_id,
                record=record,
                overrides={
                    "country_visit_id": country_visit_id,
                },
            )

        for record in plan.flights.new:
            flight_ids[record.id] = self._insert_personal_record(
                Flight,
                user_id=user_id,
                record=record,
            )

        for record in plan.trips.new:
            trip_ids[record.id] = self._insert_personal_record(
                Trip,
                user_id=user_id,
                record=record,
            )

        for record in plan.residences.new:
            self._insert_personal_record(
                Residence,
                user_id=user_id,
                record=record,
            )

        for record in plan.wishlist_entries.new:
            self._insert_personal_record(
                WishlistEntry,
                user_id=user_id,
                record=record,
            )

        # All personal records must exist before trip associations.
        self.session.flush()

        for association in plan.new_associations.country_visits:
            self.session.add(
                TripCountryVisit(
                    trip_id=self._resolve_internal_id(
                        trip_ids,
                        association.trip_id,
                    ),
                    country_visit_id=self._resolve_internal_id(
                        country_visit_ids,
                        association.country_visit_id,
                    ),
                )
            )

        for association in plan.new_associations.city_visits:
            self.session.add(
                TripCityVisit(
                    trip_id=self._resolve_internal_id(
                        trip_ids,
                        association.trip_id,
                    ),
                    city_visit_id=self._resolve_internal_id(
                        city_visit_ids,
                        association.city_visit_id,
                    ),
                )
            )

        for association in plan.new_associations.flights:
            self.session.add(
                TripFlight(
                    trip_id=self._resolve_internal_id(
                        trip_ids,
                        association.trip_id,
                    ),
                    flight_id=self._resolve_internal_id(
                        flight_ids,
                        association.flight_id,
                    ),
                )
            )

        if plan.preferences.preferences is not None:
            UserPreferencesRepository(
                self.session,
            ).apply_patch(
                user_id=user_id,
                changes=plan.preferences.preferences.model_dump(
                    mode="json",
                ),
            )

        override_repository = UserContinentOverrideRepository(
            self.session,
        )

        for override in plan.preferences.continent_overrides:
            override_repository.upsert(
                user_id=user_id,
                country_code=override.country_code,
                continent=override.continent,
            )

        self.session.flush()
