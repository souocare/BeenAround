"""Schemas for personal geographic statistics."""

from pydantic import BaseModel, Field


class ResidenceCitySummary(BaseModel):
    """Distinct city where the user has lived."""

    city_id: int
    city_name: str


class ResidenceCountrySummary(BaseModel):
    """Country where the user has lived, with known cities."""

    country_code: str
    country_name: str
    cities: list[ResidenceCitySummary] = Field(default_factory=list)


class ResidenceStatistics(BaseModel):
    """Aggregated historical residence statistics."""

    country_count: int = Field(ge=0)
    city_count: int = Field(ge=0)
    residence_count: int = Field(ge=0)

    countries: list[ResidenceCountrySummary] = Field(default_factory=list)


class WishlistCountrySummary(BaseModel):
    """Explicit country entry on the global wishlist."""

    country_code: str
    country_name: str


class WishlistCitySummary(BaseModel):
    """Explicit city entry on the global wishlist."""

    city_id: int
    city_name: str
    country_code: str
    country_name: str


class WishlistStatistics(BaseModel):
    """Aggregated global wishlist statistics."""

    country_count: int = Field(ge=0)
    city_count: int = Field(ge=0)

    countries: list[WishlistCountrySummary] = Field(default_factory=list)
    cities: list[WishlistCitySummary] = Field(default_factory=list)


class GeographyPersonalDetailsResponse(BaseModel):
    """Personal geographic details for the authenticated user."""

    residences: ResidenceStatistics
    wishlist: WishlistStatistics
