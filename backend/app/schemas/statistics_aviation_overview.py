"""Response schemas for personal aviation overview statistics."""

from pydantic import BaseModel, Field


class AviationOverviewResponse(BaseModel):
    """Additional aviation indicators not included in Statistics Overview."""

    airports_used: int = Field(ge=0)
    airlines_flown: int = Field(ge=0)
    routes_flown: int = Field(ge=0)

    flight_time_minutes: int = Field(ge=0)
    flights_with_duration: int = Field(ge=0)
