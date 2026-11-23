"""Response schemas for personal annual aviation activity."""

from pydantic import BaseModel, Field


class AviationActivityYear(BaseModel):
    """Completed aviation activity within a calendar year."""

    year: int = Field(ge=1, le=9999)

    flights: int = Field(ge=0)

    distance_km: float = Field(ge=0)

    flights_with_distance: int = Field(ge=0)


class AviationActivityResponse(BaseModel):
    """Annual aviation activity ordered from newest to oldest."""

    years: list[AviationActivityYear] = Field(
        default_factory=list,
    )
