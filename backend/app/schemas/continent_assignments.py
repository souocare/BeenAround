"""API contracts for authenticated continent assignments."""

from pydantic import BaseModel, ConfigDict, Field


class ContinentAssignmentResponse(BaseModel):
    """Effective assignment for one configurable country."""

    model_config = ConfigDict(from_attributes=True)

    country_code: str
    country_name: str
    default_continent: str
    effective_continent: str
    allowed_continents: tuple[str, ...]
    is_overridden: bool


class ContinentAssignmentsResponse(BaseModel):
    """Complete set of configurable continent assignments."""

    items: list[ContinentAssignmentResponse]


class ContinentAssignmentUpdateRequest(BaseModel):
    """Requested continent assignment for one country."""

    model_config = ConfigDict(extra="forbid")

    continent: str = Field(min_length=1)
