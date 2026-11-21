"""Response schemas for personal statistics highlights."""

from pydantic import BaseModel, Field


class MostVisitedCountry(BaseModel):
    """Country with the highest number of explicit visits."""

    country_code: str
    country_name: str
    visit_count: int = Field(ge=1)


class MostVisitedCity(BaseModel):
    """City with the highest number of explicit visits."""

    city_id: int
    city_name: str
    country_code: str
    visit_count: int = Field(ge=1)


class GeographyHighlights(BaseModel):
    """Geographic highlights for one authenticated user."""

    most_visited_country: MostVisitedCountry | None = None
    most_visited_city: MostVisitedCity | None = None
    countries_lived_in: int = Field(ge=0)


class StatisticsHighlightsResponse(BaseModel):
    """Personal statistics highlights grouped by domain."""

    geography: GeographyHighlights
