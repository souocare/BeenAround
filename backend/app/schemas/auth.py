from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field
from datetime import datetime


class AuthenticatedUserResponse(BaseModel):
    """Minimal public identity returned by authentication endpoints."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    username: str
    display_name: str | None
    is_admin: bool


class LoginRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    login: str = Field(min_length=1, max_length=320)
    password: str = Field(min_length=1, max_length=1024)


class LoginResponse(BaseModel):
    user: AuthenticatedUserResponse


class MobileLoginResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    user: AuthenticatedUserResponse


class MobileRefreshRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    refresh_token: str = Field(min_length=1, max_length=1024)


class MobileRefreshResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")

    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int


class MobileLogoutRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    refresh_token: str = Field(min_length=1, max_length=1024)


class AuthSessionResponse(BaseModel):
    """Public metadata for an authentication session."""

    model_config = ConfigDict(extra="forbid")

    id: UUID
    session_type: Literal["web", "mobile"]
    created_at: datetime
    last_used_at: datetime | None
    expires_at: datetime
    is_current: bool


class AuthSessionsResponse(BaseModel):
    """Active authentication sessions belonging to the current user."""

    model_config = ConfigDict(extra="forbid")

    sessions: list[AuthSessionResponse]
