"""Response schemas for personal Trip statistics."""

from pydantic import BaseModel, Field


class TripStatisticsOverviewResponse(BaseModel):
    """Summary of a user's organized Trips."""

    total_trips: int = Field(ge=0)

    dated_trips: int = Field(ge=0)

    countries_across_trips: int = Field(ge=0)

    trips_with_flights: int = Field(ge=0)
