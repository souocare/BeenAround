"""API schemas for administrative endpoints."""

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import (
    AwareDatetime,
    BaseModel,
    ConfigDict,
    Field,
    SecretStr,
    StrictBool,
    field_validator,
)

from app.db.diagnostics import DatabaseHealth
from app.db.migration_diagnostics import MigrationStatus
from app.schemas.identity_fields import (
    normalize_display_name,
    normalize_email,
    normalize_username,
)


class AdminApplicationOverviewResponse(BaseModel):
    """Application identity and process runtime information."""

    name: str
    version: str
    environment: str
    started_at: AwareDatetime | None
    uptime_seconds: int | None = Field(ge=0)


class AdminHealthOverviewResponse(BaseModel):
    """Application and database connectivity status."""

    api: Literal["operational"]
    database: DatabaseHealth


class AdminMigrationOverviewResponse(BaseModel):
    """Compatibility between installed and available database revisions."""

    status: MigrationStatus
    current_revisions: list[str] | None
    expected_revisions: list[str] | None


class AdminDatabaseOverviewResponse(BaseModel):
    """Non-sensitive database storage and migration information."""

    engine: str
    size_bytes: int | None = Field(ge=0)
    migrations: AdminMigrationOverviewResponse


class AdminUsersOverviewResponse(BaseModel):
    """Instance-wide account counts."""

    model_config = ConfigDict(from_attributes=True)

    registered_count: int = Field(ge=0)
    active_count: int = Field(ge=0)
    inactive_count: int = Field(ge=0)
    admin_count: int = Field(ge=0)
    active_admin_count: int = Field(ge=0)


class AdminSessionsOverviewResponse(BaseModel):
    """Instance-wide authentication session counts."""

    active_count: int = Field(ge=0)


class AdminTravelRecordsOverviewResponse(BaseModel):
    """Instance-wide counts of independently stored travel records."""

    model_config = ConfigDict(from_attributes=True)

    country_visits_count: int = Field(ge=0)
    city_visits_count: int = Field(ge=0)
    flights_count: int = Field(ge=0)
    trips_count: int = Field(ge=0)


class AdminOverviewResponse(BaseModel):
    """Privacy-conscious overview of the BeenAround installation."""

    generated_at: AwareDatetime
    application: AdminApplicationOverviewResponse
    health: AdminHealthOverviewResponse
    database: AdminDatabaseOverviewResponse
    users: AdminUsersOverviewResponse | None
    sessions: AdminSessionsOverviewResponse | None
    travel_records: AdminTravelRecordsOverviewResponse | None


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
