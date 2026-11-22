"""Response schemas for geographic visit rankings."""

from pydantic import BaseModel, Field


class CountryVisitRanking(BaseModel):
    """Country ranked by the number of explicit visits."""

    country_code: str
    country_name: str
    visit_count: int = Field(ge=1)


class CityVisitRanking(BaseModel):
    """City ranked by the number of explicit visits."""

    city_id: int
    city_name: str
    country_code: str
    country_name: str
    visit_count: int = Field(ge=1)


class GeographyRankingsResponse(BaseModel):
    """Top visited countries and cities for one user."""

    countries: list[CountryVisitRanking]
    cities: list[CityVisitRanking]
