"""Read-only personal Trip records statistics."""

from uuid import UUID

from sqlalchemy.orm import Session

from app.schemas.statistics_trip_records import (
    TripCountryRecordResponse,
    TripDurationRecordResponse,
    TripFlightRecordResponse,
    TripRecordsResponse,
)

from app.services.statistics_trip_association_records import (
    TripAssociationRecord,
    get_most_countries_trip,
    get_most_flown_flights_trip,
)

from app.services.statistics_trip_duration_records import (
    TripDurationRecord,
    get_trip_duration_records,
)


def _duration_response(
    record: TripDurationRecord | None,
) -> TripDurationRecordResponse | None:
    """Convert an internal duration record to its public schema."""

    if record is None:
        return None

    return TripDurationRecordResponse(
        trip_id=record.trip_id,
        trip_name=record.trip_name,
        started_on=record.started_on,
        ended_on=record.ended_on,
        duration_days=record.duration_days,
    )


def _country_response(
    record: TripAssociationRecord | None,
) -> TripCountryRecordResponse | None:
    """Convert a distinct-country record to its public schema."""

    if record is None:
        return None

    return TripCountryRecordResponse(
        trip_id=record.trip_id,
        trip_name=record.trip_name,
        started_on=record.started_on,
        started_on_precision=record.started_on_precision,
        country_count=record.count,
    )


def _flight_response(
    record: TripAssociationRecord | None,
) -> TripFlightRecordResponse | None:
    """Convert a completed-flight record to its public schema."""

    if record is None:
        return None

    return TripFlightRecordResponse(
        trip_id=record.trip_id,
        trip_name=record.trip_name,
        started_on=record.started_on,
        started_on_precision=record.started_on_precision,
        flight_count=record.count,
    )


def get_trip_records(
    *,
    session: Session,
    user_id: UUID,
) -> TripRecordsResponse:
    """Return the user's four independent Trip records."""

    duration_records = get_trip_duration_records(
        session=session,
        user_id=user_id,
    )

    most_countries = get_most_countries_trip(
        session=session,
        user_id=user_id,
    )

    most_flown_flights = get_most_flown_flights_trip(
        session=session,
        user_id=user_id,
    )

    return TripRecordsResponse(
        longest_trip=_duration_response(
            duration_records.longest,
        ),
        shortest_trip=_duration_response(
            duration_records.shortest,
        ),
        most_countries_trip=_country_response(
            most_countries,
        ),
        most_flown_flights_trip=_flight_response(
            most_flown_flights,
        ),
    )
