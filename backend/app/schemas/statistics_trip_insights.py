"""Response schemas for personal Trip insights."""

from pydantic import BaseModel, Field


class TripInsightsResponse(BaseModel):
    """Organization insights calculated from user-owned Trips."""

    average_countries_per_trip: float = Field(
        ge=0,
        description=(
            "Average distinct associated countries per Trip, including Trips without destinations."
        ),
    )

    average_flights_per_trip: float = Field(
        ge=0,
        description=(
            "Average associated flights per Trip, including planned and completed flights."
        ),
    )

    trips_without_dates: int = Field(
        ge=0,
        description=("Trips with neither a recorded start date nor a recorded end date."),
    )

    trips_with_completed_flights: int = Field(
        ge=0,
        description=(
            "Distinct Trips containing at least one explicitly associated completed flight."
        ),
    )
