"""API contracts for public account registration."""

from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    SecretStr,
    field_validator,
)

from app.schemas.identity_fields import (
    normalize_display_name,
    normalize_email,
    normalize_username,
)


class RegistrationRequest(BaseModel):
    """Request to create an account through public registration.

    Account activation and administrator privileges are determined
    exclusively by the registration service.
    """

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


class RegistrationResponse(BaseModel):
    """Public representation of a newly registered account.

    Registration does not establish an authentication session.
    """

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    username: str
    display_name: str | None
