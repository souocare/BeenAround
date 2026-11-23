"""Shared SQL expressions for aviation statistics."""

from sqlalchemy import func

from app.models.airline import Airline
from app.models.flight import Flight


def airline_display_name():
    """Resolve an airline name from the catalog or manual entry."""

    return func.trim(
        func.coalesce(
            Airline.name,
            Flight.airline_name,
        )
    )


def normalized_airline_name():
    """Normalize airline names for case-insensitive grouping."""

    return func.lower(airline_display_name())
