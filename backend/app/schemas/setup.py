from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.schemas.identity_fields import (
    normalize_display_name,
    normalize_email,
    normalize_username,
)


class SetupStatusResponse(BaseModel):
    setup_required: bool


class SetupRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    username: str = Field(min_length=3, max_length=32, pattern=r"^[a-z0-9_]+$")
    email: str | None = Field(default=None, max_length=320)
    display_name: str = Field(min_length=1, max_length=100)
    password: str = Field(min_length=12, max_length=1024)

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
    def validate_display_name(cls, value: str) -> str:
        normalized = normalize_display_name(value)

        if normalized is None:
            raise ValueError("Display name cannot be empty.")

        return normalized


class SetupResponse(BaseModel):
    id: UUID
    username: str
    display_name: str
    is_admin: bool

    model_config = ConfigDict(from_attributes=True)
