"""Tests for geographic milestone chronological rules."""

from datetime import date

import pytest

from app.domain.geographic_milestones import (
    DatedVisit,
    DestinationVisits,
    MilestoneStatus,
    possible_first_visit,
    select_first_destination,
    select_latest_new_destination,
)
from app.domain.visit_dates import DatePrecision


def visit(
    year: int,
    month: int = 1,
    day: int = 1,
    precision: DatePrecision = DatePrecision.DAY,
) -> DatedVisit:
    return DatedVisit(
        started_on=date(year, month, day),
        precision=precision,
    )


def destination(
    destination_id: str,
    *visits: DatedVisit,
) -> DestinationVisits:
    return DestinationVisits(
        destination_id=destination_id,
        visits=visits,
    )


def test_returns_unavailable_without_visits() -> None:
    assert select_first_destination(()).status == MilestoneStatus.UNAVAILABLE

    assert select_latest_new_destination(()).status == MilestoneStatus.UNAVAILABLE


def test_single_destination_is_known() -> None:
    destinations = (
        destination(
            "PT",
            visit(2020, precision=DatePrecision.YEAR),
        ),
    )

    first = select_first_destination(destinations)
    latest = select_latest_new_destination(destinations)

    assert first.status == MilestoneStatus.KNOWN
    assert first.destination_id == "PT"

    assert latest.status == MilestoneStatus.KNOWN
    assert latest.destination_id == "PT"


def test_identifies_first_and_latest_new_country() -> None:
    destinations = (
        destination(
            "PT",
            visit(2018, precision=DatePrecision.YEAR),
        ),
        destination(
            "ES",
            visit(2020, 3, precision=DatePrecision.MONTH),
        ),
        destination(
            "FR",
            visit(2024, 6, 15),
        ),
    )

    first = select_first_destination(destinations)
    latest = select_latest_new_destination(destinations)

    assert first.status == MilestoneStatus.KNOWN
    assert first.destination_id == "PT"

    assert latest.status == MilestoneStatus.KNOWN
    assert latest.destination_id == "FR"


def test_overlapping_partial_dates_are_ambiguous() -> None:
    destinations = (
        destination(
            "PT",
            visit(2020, precision=DatePrecision.YEAR),
        ),
        destination(
            "ES",
            visit(2020, 3, precision=DatePrecision.MONTH),
        ),
    )

    assert select_first_destination(destinations).status == MilestoneStatus.AMBIGUOUS

    assert select_latest_new_destination(destinations).status == MilestoneStatus.AMBIGUOUS


def test_same_exact_day_is_ambiguous() -> None:
    destinations = (
        destination("PT", visit(2020, 6, 10)),
        destination("ES", visit(2020, 6, 10)),
    )

    assert select_first_destination(destinations).status == MilestoneStatus.AMBIGUOUS

    assert select_latest_new_destination(destinations).status == MilestoneStatus.AMBIGUOUS


def test_repeated_visits_use_first_recorded_visit() -> None:
    destinations = (
        destination(
            "PT",
            visit(2018),
            visit(2025),
        ),
        destination(
            "ES",
            visit(2020),
        ),
    )

    first = select_first_destination(destinations)
    latest = select_latest_new_destination(destinations)

    assert first.destination_id == "PT"
    assert latest.destination_id == "ES"


def test_multiple_visits_can_narrow_first_visit_interval() -> None:
    result = possible_first_visit(
        (
            visit(2020, precision=DatePrecision.YEAR),
            visit(2020, 3, precision=DatePrecision.MONTH),
        )
    )

    assert result.earliest == date(2020, 1, 1)
    assert result.latest == date(2020, 3, 31)

    # The combined interval does not correspond to one recorded visit.
    assert result.recorded_date is None
    assert result.recorded_precision is None


def test_preserves_original_date_precision() -> None:
    result = possible_first_visit(
        (
            visit(2020, 3, precision=DatePrecision.MONTH),
            visit(2022),
        )
    )

    assert result.recorded_date == date(2020, 3, 1)
    assert result.recorded_precision == DatePrecision.MONTH


def test_rejects_empty_destination_visit_set() -> None:
    with pytest.raises(ValueError, match="At least one visit"):
        possible_first_visit(())


def test_ambiguity_can_affect_first_but_not_latest() -> None:
    destinations = (
        destination(
            "PT",
            visit(2020, 1, precision=DatePrecision.MONTH),
        ),
        destination(
            "ES",
            visit(2020, precision=DatePrecision.YEAR),
        ),
        destination(
            "FR",
            visit(2024, precision=DatePrecision.YEAR),
        ),
    )

    assert select_first_destination(destinations).status == MilestoneStatus.AMBIGUOUS

    latest = select_latest_new_destination(destinations)

    assert latest.status == MilestoneStatus.KNOWN
    assert latest.destination_id == "FR"


def test_latest_new_destination_ignores_later_repeat_visits() -> None:
    destinations = (
        destination(
            "PT",
            visit(2015),
            visit(2026),
        ),
        destination(
            "ES",
            visit(2023),
        ),
    )

    latest = select_latest_new_destination(destinations)

    assert latest.status == MilestoneStatus.KNOWN
    assert latest.destination_id == "ES"
