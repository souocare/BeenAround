"""Read personal travel records and their required reference data."""

from collections.abc import Sequence
from dataclasses import dataclass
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
    ExportRecord,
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

ExportRecordType = TypeVar(
    "ExportRecordType",
    bound=ExportRecord,
)

PersonalRecord = CountryVisit | CityVisit | Flight | Trip | Residence | WishlistEntry


class PersonalExportIntegrityError(Exception):
    """The personal export contains inconsistent record relationships."""


def _serialize_records(
    schema: type[ExportModelType],
    records: Sequence[object],
) -> list[ExportModelType]:
    """Serialize records using an explicit export field allowlist."""

    return [schema.model_validate(record) for record in records]


def _build_identity_map(
    records: Sequence[PersonalRecord],
) -> dict[UUID, UUID]:
    """Map internal record IDs to stable portable identities."""

    identities = {record.id: record.portable_id for record in records}

    if len(identities) != len(records):
        raise PersonalExportIntegrityError("Duplicate internal record identity.")

    if len(set(identities.values())) != len(identities):
        raise PersonalExportIntegrityError("Duplicate portable record identity.")

    return identities


def _resolve_portable_id(
    identities: dict[UUID, UUID],
    record_id: UUID,
) -> UUID:
    """Resolve an internal identity within the user's exported records."""

    try:
        return identities[record_id]
    except KeyError:
        raise PersonalExportIntegrityError("Missing portable record identity.") from None


def _translate_record_ids(
    records: Sequence[ExportRecordType],
    identities: dict[UUID, UUID],
) -> list[ExportRecordType]:
    """Replace internal record identities with portable identities."""

    translated = [
        record.model_copy(
            update={
                "id": _resolve_portable_id(
                    identities,
                    record.id,
                ),
            }
        )
        for record in records
    ]

    return sorted(
        translated,
        key=lambda record: record.id,
    )


@dataclass(frozen=True)
class _PortableIdentityMaps:
    """Ownership-scoped identities for each personal record type."""

    country_visits: dict[UUID, UUID]
    city_visits: dict[UUID, UUID]
    flights: dict[UUID, UUID]
    trips: dict[UUID, UUID]
    residences: dict[UUID, UUID]
    wishlist_entries: dict[UUID, UUID]


class PersonalExportRepository:
    """Read the complete exportable dataset belonging to one user.

    The caller owns the database transaction.

    All personal records are scoped to the supplied user. Reference
    catalog records are restricted to entities required by those
    personal records.

    Personal relationships are validated using internal database
    identities before being translated into portable identities.
    """

    def __init__(self, session: Session) -> None:
        self._session = session

    def get_personal_data(
        self,
        *,
        user_id: UUID,
        preferences: ExportPreferences,
    ) -> ExportPersonalData:
        """Return all personal records using stable portable identities."""

        country_visit_records = self._session.scalars(
            select(CountryVisit).where(CountryVisit.user_id == user_id).order_by(CountryVisit.id)
        ).all()

        city_visit_records = self._session.scalars(
            select(CityVisit).where(CityVisit.user_id == user_id).order_by(CityVisit.id)
        ).all()

        flight_records = self._session.scalars(
            select(Flight).where(Flight.user_id == user_id).order_by(Flight.id)
        ).all()

        trip_records = self._session.scalars(
            select(Trip).where(Trip.user_id == user_id).order_by(Trip.id)
        ).all()

        residence_records = self._session.scalars(
            select(Residence).where(Residence.user_id == user_id).order_by(Residence.id)
        ).all()

        wishlist_records = self._session.scalars(
            select(WishlistEntry).where(WishlistEntry.user_id == user_id).order_by(WishlistEntry.id)
        ).all()

        identities = _PortableIdentityMaps(
            country_visits=_build_identity_map(
                country_visit_records,
            ),
            city_visits=_build_identity_map(
                city_visit_records,
            ),
            flights=_build_identity_map(
                flight_records,
            ),
            trips=_build_identity_map(
                trip_records,
            ),
            residences=_build_identity_map(
                residence_records,
            ),
            wishlist_entries=_build_identity_map(
                wishlist_records,
            ),
        )

        trip_associations = self._get_trip_associations(
            user_id=user_id,
        )

        continent_overrides = _serialize_records(
            ExportContinentOverride,
            UserContinentOverrideRepository(
                self._session,
            ).list_by_user(
                user_id=user_id,
            ),
        )

        data = ExportPersonalData(
            country_visits=_serialize_records(
                ExportCountryVisit,
                country_visit_records,
            ),
            city_visits=_serialize_records(
                ExportCityVisit,
                city_visit_records,
            ),
            flights=_serialize_records(
                ExportFlight,
                flight_records,
            ),
            trips=_serialize_records(
                ExportTrip,
                trip_records,
            ),
            residences=_serialize_records(
                ExportResidence,
                residence_records,
            ),
            wishlist_entries=_serialize_records(
                ExportWishlistEntry,
                wishlist_records,
            ),
            trip_associations=trip_associations,
            preferences=preferences,
            continent_overrides=continent_overrides,
        )

        # Validate ownership using internal database identities.
        self._validate_personal_relationships(data)

        # Only translate identities after all relationships are valid.
        return self._translate_personal_data(
            data=data,
            identities=identities,
        )

    @staticmethod
    def _translate_personal_data(
        *,
        data: ExportPersonalData,
        identities: _PortableIdentityMaps,
    ) -> ExportPersonalData:
        """Translate personal identities and their relationships."""

        city_visits = [
            visit.model_copy(
                update={
                    "id": _resolve_portable_id(
                        identities.city_visits,
                        visit.id,
                    ),
                    "country_visit_id": (
                        _resolve_portable_id(
                            identities.country_visits,
                            visit.country_visit_id,
                        )
                        if visit.country_visit_id is not None
                        else None
                    ),
                }
            )
            for visit in data.city_visits
        ]

        trip_associations = PersonalExportRepository._translate_trip_associations(
            associations=data.trip_associations,
            identities=identities,
        )

        return ExportPersonalData(
            country_visits=_translate_record_ids(
                data.country_visits,
                identities.country_visits,
            ),
            city_visits=sorted(
                city_visits,
                key=lambda visit: visit.id,
            ),
            flights=_translate_record_ids(
                data.flights,
                identities.flights,
            ),
            trips=_translate_record_ids(
                data.trips,
                identities.trips,
            ),
            residences=_translate_record_ids(
                data.residences,
                identities.residences,
            ),
            wishlist_entries=_translate_record_ids(
                data.wishlist_entries,
                identities.wishlist_entries,
            ),
            trip_associations=trip_associations,
            preferences=data.preferences,
            continent_overrides=data.continent_overrides,
        )

    @staticmethod
    def _translate_trip_associations(
        *,
        associations: ExportTripAssociations,
        identities: _PortableIdentityMaps,
    ) -> ExportTripAssociations:
        """Translate both endpoints of each trip association."""

        country_visits = [
            ExportTripCountryVisit(
                trip_id=_resolve_portable_id(
                    identities.trips,
                    association.trip_id,
                ),
                country_visit_id=_resolve_portable_id(
                    identities.country_visits,
                    association.country_visit_id,
                ),
            )
            for association in associations.country_visits
        ]

        city_visits = [
            ExportTripCityVisit(
                trip_id=_resolve_portable_id(
                    identities.trips,
                    association.trip_id,
                ),
                city_visit_id=_resolve_portable_id(
                    identities.city_visits,
                    association.city_visit_id,
                ),
            )
            for association in associations.city_visits
        ]

        flights = [
            ExportTripFlight(
                trip_id=_resolve_portable_id(
                    identities.trips,
                    association.trip_id,
                ),
                flight_id=_resolve_portable_id(
                    identities.flights,
                    association.flight_id,
                ),
            )
            for association in associations.flights
        ]

        return ExportTripAssociations(
            country_visits=sorted(
                country_visits,
                key=lambda association: (
                    association.trip_id,
                    association.country_visit_id,
                ),
            ),
            city_visits=sorted(
                city_visits,
                key=lambda association: (
                    association.trip_id,
                    association.city_visit_id,
                ),
            ),
            flights=sorted(
                flights,
                key=lambda association: (
                    association.trip_id,
                    association.flight_id,
                ),
            ),
        )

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
