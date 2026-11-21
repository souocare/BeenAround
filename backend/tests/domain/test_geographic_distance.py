"""Tests for geographic distance calculations."""

import pytest

from app.domain.geographic_distance import (
    great_circle_distance_km,
)


def test_distance_between_identical_coordinates_is_zero() -> None:
    distance = great_circle_distance_km(
        start_latitude=38.7742,
        start_longitude=-9.1342,
        end_latitude=38.7742,
        end_longitude=-9.1342,
    )

    assert distance == pytest.approx(0.0)


def test_distance_between_lisbon_and_porto() -> None:
    distance = great_circle_distance_km(
        start_latitude=38.7742,
        start_longitude=-9.1342,
        end_latitude=41.2481,
        end_longitude=-8.6814,
    )

    # Approximate great-circle distance, not road distance.
    assert 270 < distance < 280


def test_distance_is_symmetric() -> None:
    forward = great_circle_distance_km(
        start_latitude=38.7742,
        start_longitude=-9.1342,
        end_latitude=51.4700,
        end_longitude=-0.4543,
    )

    backward = great_circle_distance_km(
        start_latitude=51.4700,
        start_longitude=-0.4543,
        end_latitude=38.7742,
        end_longitude=-9.1342,
    )

    assert forward == pytest.approx(backward)


def test_distance_between_opposite_points() -> None:
    distance = great_circle_distance_km(
        start_latitude=0,
        start_longitude=0,
        end_latitude=0,
        end_longitude=180,
    )

    assert distance == pytest.approx(
        20015.114,
        abs=0.1,
    )
