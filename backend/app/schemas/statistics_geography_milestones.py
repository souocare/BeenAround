"""Response schemas for geographic travel milestones."""

from datetime import date as Date

from pydantic import BaseModel

from app.domain.geographic_milestones import MilestoneStatus
from app.domain.visit_dates import DatePrecision


class CountryMilestoneDestination(BaseModel):
    """Country identified by a geographic milestone."""

    country_code: str
    country_name: str


class CityMilestoneDestination(BaseModel):
    """City identified by a geographic milestone."""

    city_id: int
    city_name: str
    country_code: str
    country_name: str


class CountryMilestone(BaseModel):
    """Chronological milestone involving a country."""

    status: MilestoneStatus

    destination: CountryMilestoneDestination | None = None

    date: Date | None = None
    precision: DatePrecision | None = None

    earliest_possible: Date | None = None
    latest_possible: Date | None = None


class CityMilestone(BaseModel):
    """Chronological milestone involving a city."""

    status: MilestoneStatus

    destination: CityMilestoneDestination | None = None

    date: Date | None = None
    precision: DatePrecision | None = None

    earliest_possible: Date | None = None
    latest_possible: Date | None = None


class GeographyMilestonesResponse(BaseModel):
    """Personal geographic milestones for the authenticated user."""

    first_country: CountryMilestone
    latest_new_country: CountryMilestone

    first_city: CityMilestone
    latest_new_city: CityMilestone
