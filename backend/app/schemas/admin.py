"""API schemas for administrative endpoints."""

from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StrictBool
from pydantic import SecretStr, field_validator

from app.schemas.identity_fields import (
    normalize_display_name,
    normalize_email,
    normalize_username,
)


class AdminOverviewResponse(BaseModel):
    """Minimal information about the BeenAround installation."""

    users_count: int = Field(ge=0)


class AdminUserResponse(BaseModel):
    """Account information visible to instance administrators."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    username: str
    email: str | None
    display_name: str | None
    is_active: bool
    is_admin: bool
    created_at: datetime


class AdminUsersListResponse(BaseModel):
    """Paginated administrative user listing."""

    items: list[AdminUserResponse]
    total: int = Field(ge=0)
    limit: int = Field(ge=1, le=100)
    offset: int = Field(ge=0)


class AdminUserCreateRequest(BaseModel):
    """Request to create a user through instance administration."""

    model_config = ConfigDict(extra="forbid")

    username: str = Field(
        min_length=3,
        max_length=32,
        pattern=r"^[a-z0-9_]+$",
    )

    email: str | None = Field(
        default=None,
        max_length=320,
    )

    display_name: str | None = Field(
        default=None,
        max_length=100,
    )

    password: SecretStr = Field(
        min_length=12,
        max_length=1024,
    )

    is_admin: bool = False
    is_active: bool = True

    @field_validator("username", mode="before")
    @classmethod
    def validate_username(cls, value: object) -> object:
        return normalize_username(value)

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str | None) -> str | None:
        return normalize_email(value)

    @field_validator("display_name")
    @classmethod
    def validate_display_name(cls, value: str | None) -> str | None:
        return normalize_display_name(value)


class AdminUserStatusRequest(BaseModel):
    """Administrative request to activate or deactivate an account."""

    model_config = ConfigDict(extra="forbid")

    is_active: StrictBool


class AdminUserAdminStatusRequest(BaseModel):
    """Administrative request to grant or revoke administrator privileges."""

    model_config = ConfigDict(extra="forbid")

    is_admin: StrictBool


class AdminUserPasswordResetRequest(BaseModel):
    """Administrative request to replace another user's password."""

    model_config = ConfigDict(extra="forbid")

    new_password: SecretStr = Field(
        min_length=12,
        max_length=1024,
    )


class AdminSessionRevocationResponse(BaseModel):
    """Result of revoking all authentication sessions for an account."""

    revoked_count: int = Field(ge=0)
