"""Geographic distance calculations."""

from math import asin, cos, radians, sin, sqrt


EARTH_RADIUS_KM = 6371.0088


def great_circle_distance_km(
    *,
    start_latitude: float,
    start_longitude: float,
    end_latitude: float,
    end_longitude: float,
) -> float:
    """Calculate the shortest distance between two geographic points.

    Uses the Haversine formula and the Earth's mean radius.

    The result is an approximate great-circle distance, not
    the actual distance traveled along a flight route.
    """

    latitude_1 = radians(start_latitude)
    longitude_1 = radians(start_longitude)

    latitude_2 = radians(end_latitude)
    longitude_2 = radians(end_longitude)

    latitude_difference = latitude_2 - latitude_1
    longitude_difference = longitude_2 - longitude_1

    haversine = (
        sin(latitude_difference / 2) ** 2
        + cos(latitude_1) * cos(latitude_2) * sin(longitude_difference / 2) ** 2
    )

    # Protect against floating-point inaccuracies.
    haversine = min(1.0, max(0.0, haversine))

    return 2 * EARTH_RADIUS_KM * asin(sqrt(haversine))
