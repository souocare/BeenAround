from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    SecretStr,
    field_validator,
    model_validator,
)

from app.schemas.identity_fields import (
    normalize_display_name,
    normalize_email,
    normalize_username,
)


class AccountResponse(BaseModel):
    """Public account information for the authenticated user."""

    model_config = ConfigDict(from_attributes=True)

    id: UUID
    username: str
    display_name: str | None
    email: str | None
    is_admin: bool


class AccountUpdateRequest(BaseModel):
    """Partial update of the authenticated user's personal information."""

    model_config = ConfigDict(extra="forbid")

    username: str | None = Field(
        default=None,
        min_length=3,
        max_length=32,
        pattern=r"^[a-z0-9_]+$",
    )

    display_name: str | None = Field(
        default=None,
        max_length=100,
    )

    email: str | None = Field(
        default=None,
        max_length=320,
    )

    @field_validator("username", mode="before")
    @classmethod
    def validate_username(cls, value: object) -> object:
        return normalize_username(value)

    @field_validator("display_name")
    @classmethod
    def validate_display_name(cls, value: str | None) -> str | None:
        return normalize_display_name(value)

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str | None) -> str | None:
        return normalize_email(value)

    @model_validator(mode="after")
    def validate_required_fields(self) -> "AccountUpdateRequest":
        if "username" in self.model_fields_set and self.username is None:
            raise ValueError("Username cannot be null.")

        return self


class PasswordChangeRequest(BaseModel):
    """Request to change the authenticated user's password."""

    model_config = ConfigDict(extra="forbid")

    current_password: SecretStr = Field(
        min_length=1,
        max_length=1024,
    )

    new_password: SecretStr = Field(
        min_length=12,
        max_length=1024,
    )


class AccountDeletionRequest(BaseModel):
    """Request to permanently delete the authenticated account."""

    model_config = ConfigDict(
        extra="forbid",
        hide_input_in_errors=True,
    )

    current_password: SecretStr = Field(
        min_length=1,
        max_length=1024,
    )
