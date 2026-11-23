"""Pure domain rules for geographic travel milestones."""

from dataclasses import dataclass
from datetime import date
from enum import StrEnum
from typing import TypeVar

from app.domain.visit_dates import DatePrecision, partial_date_bounds


class MilestoneStatus(StrEnum):
    """Availability of a chronological milestone."""

    KNOWN = "known"
    AMBIGUOUS = "ambiguous"
    UNAVAILABLE = "unavailable"


@dataclass(frozen=True)
class DatedVisit:
    """A visit's recorded start date and declared precision."""

    started_on: date
    precision: DatePrecision


@dataclass(frozen=True)
class PossibleFirstVisit:
    """Possible date interval of a destination's earliest visit."""

    earliest: date
    latest: date
    recorded_date: date | None
    recorded_precision: DatePrecision | None


@dataclass(frozen=True)
class DestinationVisits:
    """All explicit visits to a single destination."""

    destination_id: str | int
    visits: tuple[DatedVisit, ...]


@dataclass(frozen=True)
class MilestoneSelection:
    """Result of identifying a chronological destination milestone."""

    status: MilestoneStatus
    destination_id: str | int | None = None
    first_visit: PossibleFirstVisit | None = None


def possible_first_visit(
    visits: tuple[DatedVisit, ...],
) -> PossibleFirstVisit:
    """Determine the possible interval of a destination's first visit.

    Every visit has a possible start-date interval.

    The destination's first visit is the minimum actual start date
    across its visit records. Therefore:

    - Earliest possible first visit = minimum lower bound.
    - Latest possible first visit = minimum upper bound.

    Preserve the original recorded date only when one visit's interval
    exactly describes the resulting first-visit interval.
    """

    if not visits:
        raise ValueError("At least one visit is required.")

    bounds = [
        partial_date_bounds(
            visit.started_on,
            visit.precision,
        )
        for visit in visits
    ]

    earliest = min(start for start, _ in bounds)
    latest = min(end for _, end in bounds)

    matching_visits = [
        visit
        for visit, (start, end) in zip(
            visits,
            bounds,
            strict=True,
        )
        if start == earliest and end == latest
    ]

    recorded_visit = matching_visits[0] if matching_visits else None

    return PossibleFirstVisit(
        earliest=earliest,
        latest=latest,
        recorded_date=(recorded_visit.started_on if recorded_visit is not None else None),
        recorded_precision=(recorded_visit.precision if recorded_visit is not None else None),
    )


def _prepare_destinations(
    destinations: tuple[DestinationVisits, ...],
) -> list[tuple[str | int, PossibleFirstVisit]]:
    """Build first-visit intervals for destinations with recorded visits."""

    return [
        (
            destination.destination_id,
            possible_first_visit(destination.visits),
        )
        for destination in destinations
        if destination.visits
    ]


def select_first_destination(
    destinations: tuple[DestinationVisits, ...],
) -> MilestoneSelection:
    """Select a destination proven to have been visited first."""

    candidates = _prepare_destinations(destinations)

    if not candidates:
        return MilestoneSelection(
            status=MilestoneStatus.UNAVAILABLE,
        )

    if len(candidates) == 1:
        destination_id, first_visit = candidates[0]

        return MilestoneSelection(
            status=MilestoneStatus.KNOWN,
            destination_id=destination_id,
            first_visit=first_visit,
        )

    for destination_id, first_visit in candidates:
        if all(
            first_visit.latest < other_first_visit.earliest
            for other_id, other_first_visit in candidates
            if other_id != destination_id
        ):
            return MilestoneSelection(
                status=MilestoneStatus.KNOWN,
                destination_id=destination_id,
                first_visit=first_visit,
            )

    return MilestoneSelection(
        status=MilestoneStatus.AMBIGUOUS,
    )


def select_latest_new_destination(
    destinations: tuple[DestinationVisits, ...],
) -> MilestoneSelection:
    """Select the destination proven to have been discovered last.

    The comparison uses each destination's first recorded visit,
    rather than the most recent repeated visit.
    """

    candidates = _prepare_destinations(destinations)

    if not candidates:
        return MilestoneSelection(
            status=MilestoneStatus.UNAVAILABLE,
        )

    if len(candidates) == 1:
        destination_id, first_visit = candidates[0]

        return MilestoneSelection(
            status=MilestoneStatus.KNOWN,
            destination_id=destination_id,
            first_visit=first_visit,
        )

    for destination_id, first_visit in candidates:
        if all(
            first_visit.earliest > other_first_visit.latest
            for other_id, other_first_visit in candidates
            if other_id != destination_id
        ):
            return MilestoneSelection(
                status=MilestoneStatus.KNOWN,
                destination_id=destination_id,
                first_visit=first_visit,
            )

    return MilestoneSelection(
        status=MilestoneStatus.AMBIGUOUS,
    )
