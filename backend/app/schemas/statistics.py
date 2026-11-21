"""Response schemas for personal travel statistics."""

from pydantic import BaseModel, Field


class GeographicCoverageCount(BaseModel):
    """Explored destinations relative to the geographic catalog."""

    explored: int = Field(ge=0)
    total: int = Field(ge=0)
    percentage: float = Field(ge=0, le=100)


class ContinentCoverage(GeographicCoverageCount):
    """Geographic coverage for one continent."""

    name: str


class GeographicCoverageResponse(BaseModel):
    """World and continent-level geographic coverage."""

    world: GeographicCoverageCount
    continents: list[ContinentCoverage]


class StatisticsOverviewSummary(BaseModel):
    """Main indicators displayed in the Statistics Overview."""

    countries: int = Field(ge=0)
    cities: int = Field(ge=0)
    continents: int = Field(ge=0)

    flights: int = Field(ge=0)
    trips: int = Field(ge=0)

    distance_km: float = Field(ge=0)

    flights_with_distance: int = Field(ge=0)


class StatisticsOverviewResponse(BaseModel):
    """Geographic exploration and main travel indicators."""

    exploration: GeographicCoverageResponse
    summary: StatisticsOverviewSummary


class StatisticsTimelineYear(BaseModel):
    """Travel activity associated with a calendar year."""

    year: int = Field(ge=1, le=9999)

    new_countries: int = Field(ge=0)
    new_cities: int = Field(ge=0)

    flights: int = Field(ge=0)
    trips: int = Field(ge=0)


class StatisticsTimelineResponse(BaseModel):
    """Chronologically ordered annual travel activity."""

    years: list[StatisticsTimelineYear]
