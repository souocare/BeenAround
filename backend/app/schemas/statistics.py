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
