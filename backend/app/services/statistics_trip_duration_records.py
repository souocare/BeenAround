"""Shared duration records for user-owned Trips."""

from dataclasses import dataclass
from datetime import date
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.trip import Trip


@dataclass(frozen=True)
class TripDurationRecord:
    """A Trip with an exact, calculable calendar duration."""

    trip_id: UUID
    trip_name: str

    started_on: date
    ended_on: date

    duration_days: int


@dataclass(frozen=True)
class TripDurationRecords:
    """Longest and shortest Trips with known exact durations."""

    longest: TripDurationRecord | None
    shortest: TripDurationRecord | None


def get_trip_duration_records(
    *,
    session: Session,
    user_id: UUID,
) -> TripDurationRecords:
    """Select the user's longest and shortest dated Trips.

    Both dates must have day precision.

    Durations are inclusive of the departure and return
    calendar days.

    Ties prefer the earliest start date, followed by UUID.
    """

    trips = session.scalars(
        select(Trip).where(
            Trip.user_id == user_id,
            Trip.started_on.is_not(None),
            Trip.ended_on.is_not(None),
            Trip.started_on_precision == "day",
            Trip.ended_on_precision == "day",
        )
    ).all()

    records: list[TripDurationRecord] = []

    for trip in trips:
        started_on = trip.started_on
        ended_on = trip.ended_on

        if started_on is None or ended_on is None:
            continue

        duration_days = (ended_on - started_on).days + 1

        if duration_days < 1:
            continue

        records.append(
            TripDurationRecord(
                trip_id=trip.id,
                trip_name=trip.name,
                started_on=started_on,
                ended_on=ended_on,
                duration_days=duration_days,
            )
        )

    if not records:
        return TripDurationRecords(
            longest=None,
            shortest=None,
        )

    longest = min(
        records,
        key=lambda record: (
            -record.duration_days,
            record.started_on,
            str(record.trip_id),
        ),
    )

    shortest = min(
        records,
        key=lambda record: (
            record.duration_days,
            record.started_on,
            str(record.trip_id),
        ),
    )

    return TripDurationRecords(
        longest=longest,
        shortest=shortest,
    )
