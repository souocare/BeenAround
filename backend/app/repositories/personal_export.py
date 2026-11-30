"""Read personal travel records and their required reference data."""

from collections.abc import Sequence
from typing import TypeVar
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.airline import Airline
from app.models.airport import Airport
from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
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
from app.schemas.personal_export import (
    ExportAirline,
    ExportAirport,
    ExportCity,
    ExportCityVisit,
    ExportContinentOverride,
    ExportCountry,
    ExportCountryVisit,
    ExportFlight,
    ExportModel,
    ExportPersonalData,
    ExportPreferences,
    ExportReferenceData,
    ExportResidence,
    ExportTrip,
    ExportTripAssociations,
    ExportTripCityVisit,
    ExportTripCountryVisit,
    ExportTripFlight,
    ExportWishlistEntry,
)


ExportModelType = TypeVar(
    "ExportModelType",
    bound=ExportModel,
)


class PersonalExportIntegrityError(Exception):
    """The personal export contains inconsistent record relationships."""


def _serialize_records(
    schema: type[ExportModelType],
    records: Sequence[object],
) -> list[ExportModelType]:
    """Serialize records using an explicit export field allowlist."""

    return [schema.model_validate(record) for record in records]


class PersonalExportRepository:
    """Read the complete exportable dataset belonging to one user.

    The caller owns the database transaction.

    All personal records are scoped to the supplied user. Reference
    catalog records are restricted to entities required by those
    personal records.
    """

    def __init__(self, session: Session) -> None:
        self._session = session

    def get_personal_data(
        self,
        *,
        user_id: UUID,
        preferences: ExportPreferences,
    ) -> ExportPersonalData:
        """Return all personal records and their relationships."""

        country_visits = _serialize_records(
            ExportCountryVisit,
            self._session.scalars(
                select(CountryVisit)
                .where(CountryVisit.user_id == user_id)
                .order_by(CountryVisit.id)
            ).all(),
        )

        city_visits = _serialize_records(
            ExportCityVisit,
            self._session.scalars(
                select(CityVisit).where(CityVisit.user_id == user_id).order_by(CityVisit.id)
            ).all(),
        )

        flights = _serialize_records(
            ExportFlight,
            self._session.scalars(
                select(Flight).where(Flight.user_id == user_id).order_by(Flight.id)
            ).all(),
        )

        trips = _serialize_records(
            ExportTrip,
            self._session.scalars(
                select(Trip).where(Trip.user_id == user_id).order_by(Trip.id)
            ).all(),
        )

        residences = _serialize_records(
            ExportResidence,
            self._session.scalars(
                select(Residence).where(Residence.user_id == user_id).order_by(Residence.id)
            ).all(),
        )

        wishlist_entries = _serialize_records(
            ExportWishlistEntry,
            self._session.scalars(
                select(WishlistEntry)
                .where(WishlistEntry.user_id == user_id)
                .order_by(WishlistEntry.id)
            ).all(),
        )

        trip_associations = self._get_trip_associations(
            user_id=user_id,
        )

        continent_overrides = _serialize_records(
            ExportContinentOverride,
            UserContinentOverrideRepository(self._session).list_by_user(
                user_id=user_id,
            ),
        )

        data = ExportPersonalData(
            country_visits=country_visits,
            city_visits=city_visits,
            flights=flights,
            trips=trips,
            residences=residences,
            wishlist_entries=wishlist_entries,
            trip_associations=trip_associations,
            preferences=preferences,
            continent_overrides=continent_overrides,
        )

        self._validate_personal_relationships(data)

        return data

    def _get_trip_associations(
        self,
        *,
        user_id: UUID,
    ) -> ExportTripAssociations:
        """Read associations belonging to the user's trips."""

        country_visits = _serialize_records(
            ExportTripCountryVisit,
            self._session.scalars(
                select(TripCountryVisit)
                .join(
                    Trip,
                    Trip.id == TripCountryVisit.trip_id,
                )
                .where(Trip.user_id == user_id)
                .order_by(
                    TripCountryVisit.trip_id,
                    TripCountryVisit.country_visit_id,
                )
            ).all(),
        )

        city_visits = _serialize_records(
            ExportTripCityVisit,
            self._session.scalars(
                select(TripCityVisit)
                .join(
                    Trip,
                    Trip.id == TripCityVisit.trip_id,
                )
                .where(Trip.user_id == user_id)
                .order_by(
                    TripCityVisit.trip_id,
                    TripCityVisit.city_visit_id,
                )
            ).all(),
        )

        flights = _serialize_records(
            ExportTripFlight,
            self._session.scalars(
                select(TripFlight)
                .join(
                    Trip,
                    Trip.id == TripFlight.trip_id,
                )
                .where(Trip.user_id == user_id)
                .order_by(
                    TripFlight.trip_id,
                    TripFlight.flight_id,
                )
            ).all(),
        )

        return ExportTripAssociations(
            country_visits=country_visits,
            city_visits=city_visits,
            flights=flights,
        )

    @staticmethod
    def _validate_personal_relationships(
        data: ExportPersonalData,
    ) -> None:
        """Ensure all personal relationships resolve within the export."""

        country_visit_ids = {record.id for record in data.country_visits}

        city_visit_ids = {record.id for record in data.city_visits}

        flight_ids = {record.id for record in data.flights}

        trip_ids = {record.id for record in data.trips}

        for visit in data.city_visits:
            if (
                visit.country_visit_id is not None
                and visit.country_visit_id not in country_visit_ids
            ):
                raise PersonalExportIntegrityError("Invalid city visit relationship.")

        for association in data.trip_associations.country_visits:
            if (
                association.trip_id not in trip_ids
                or association.country_visit_id not in country_visit_ids
            ):
                raise PersonalExportIntegrityError("Invalid trip country visit relationship.")

        for association in data.trip_associations.city_visits:
            if (
                association.trip_id not in trip_ids
                or association.city_visit_id not in city_visit_ids
            ):
                raise PersonalExportIntegrityError("Invalid trip city visit relationship.")

        for association in data.trip_associations.flights:
            if association.trip_id not in trip_ids or association.flight_id not in flight_ids:
                raise PersonalExportIntegrityError("Invalid trip flight relationship.")

    def get_reference_data(
        self,
        *,
        data: ExportPersonalData,
    ) -> ExportReferenceData:
        """Resolve the complete catalog subset required by the export."""

        country_codes = {visit.country_code for visit in data.country_visits}

        country_codes.update(residence.country_code for residence in data.residences)

        country_codes.update(
            entry.country_code for entry in data.wishlist_entries if entry.country_code is not None
        )

        country_codes.update(override.country_code for override in data.continent_overrides)

        city_ids = {visit.city_id for visit in data.city_visits}

        city_ids.update(
            residence.city_id for residence in data.residences if residence.city_id is not None
        )

        city_ids.update(
            entry.city_id for entry in data.wishlist_entries if entry.city_id is not None
        )

        airport_ids = {flight.departure_airport_id for flight in data.flights}

        airport_ids.update(flight.arrival_airport_id for flight in data.flights)

        airline_ids = {
            flight.airline_id for flight in data.flights if flight.airline_id is not None
        }

        cities = self._get_cities(city_ids)
        airports = self._get_airports(airport_ids)
        airlines = self._get_airlines(airline_ids)

        # Resolve indirect country dependencies.

        country_codes.update(city.country_code for city in cities)

        country_codes.update(
            airport.country_code for airport in airports if airport.country_code is not None
        )

        countries = self._get_countries(country_codes)

        return ExportReferenceData(
            countries=countries,
            cities=cities,
            airports=airports,
            airlines=airlines,
        )

    def _get_countries(
        self,
        codes: set[str],
    ) -> list[ExportCountry]:
        if not codes:
            return []

        records = _serialize_records(
            ExportCountry,
            self._session.scalars(
                select(Country).where(Country.code.in_(sorted(codes))).order_by(Country.code)
            ).all(),
        )

        if {record.code for record in records} != codes:
            raise PersonalExportIntegrityError("Missing country reference.")

        return records

    def _get_cities(
        self,
        ids: set[int],
    ) -> list[ExportCity]:
        if not ids:
            return []

        records = _serialize_records(
            ExportCity,
            self._session.scalars(
                select(City).where(City.id.in_(sorted(ids))).order_by(City.id)
            ).all(),
        )

        if {record.id for record in records} != ids:
            raise PersonalExportIntegrityError("Missing city reference.")

        return records

    def _get_airports(
        self,
        ids: set[int],
    ) -> list[ExportAirport]:
        if not ids:
            return []

        records = _serialize_records(
            ExportAirport,
            self._session.scalars(
                select(Airport).where(Airport.id.in_(sorted(ids))).order_by(Airport.id)
            ).all(),
        )

        if {record.id for record in records} != ids:
            raise PersonalExportIntegrityError("Missing airport reference.")

        return records

    def _get_airlines(
        self,
        ids: set[int],
    ) -> list[ExportAirline]:
        if not ids:
            return []

        records = _serialize_records(
            ExportAirline,
            self._session.scalars(
                select(Airline).where(Airline.id.in_(sorted(ids))).order_by(Airline.id)
            ).all(),
        )

        if {record.id for record in records} != ids:
            raise PersonalExportIntegrityError("Missing airline reference.")

        return records
