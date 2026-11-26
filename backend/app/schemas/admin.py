"""API schemas for administrative endpoints."""

from pydantic import BaseModel, Field


class AdminOverviewResponse(BaseModel):
    """Minimal information about the BeenAround installation."""

    users_count: int = Field(ge=0)
