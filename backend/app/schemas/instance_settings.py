"""API schemas for persistent instance-wide settings."""

from typing import Self
from unicodedata import category

from pydantic import (
    AwareDatetime,
    BaseModel,
    ConfigDict,
    Field,
    StrictBool,
    field_validator,
    model_validator,
)


class InstanceSettingsUpdateRequest(BaseModel):
    """Partial administrative update of instance settings."""

    model_config = ConfigDict(
        extra="forbid",
        strict=True,
    )

    instance_name: str | None = Field(
        default=None,
        min_length=1,
        max_length=100,
    )

    instance_description: str | None = Field(
        default=None,
        max_length=500,
    )

    allow_public_registration: StrictBool | None = None

    @field_validator("instance_name", mode="before")
    @classmethod
    def validate_instance_name(cls, value: object) -> object:
        """Normalize and validate a single-line instance name."""

        if not isinstance(value, str):
            return value

        normalized = value.strip()

        if normalized and normalized.splitlines() != [normalized]:
            raise ValueError("Instance name must be a single line.")

        if any(category(character) == "Cc" for character in normalized):
            raise ValueError(
                "Instance name cannot contain control characters."
            )

        return normalized

    @field_validator("instance_description", mode="before")
    @classmethod
    def validate_instance_description(cls, value: object) -> object:
        """Normalize an optional multiline plain-text description."""

        if not isinstance(value, str):
            return value

        normalized = (
            value.replace("\r\n", "\n")
            .replace("\r", "\n")
            .strip()
        )

        if any(
            category(character) == "Cc"
            and character not in "\n\t"
            for character in normalized
        ):
            raise ValueError(
                "Instance description cannot contain unsupported control characters."
            )

        return normalized or None

    @model_validator(mode="after")
    def validate_required_fields(self) -> Self:
        """Reject explicit null values for non-nullable settings."""

        if (
            "instance_name" in self.model_fields_set
            and self.instance_name is None
        ):
            raise ValueError("Instance name cannot be null.")

        if (
            "allow_public_registration" in self.model_fields_set
            and self.allow_public_registration is None
        ):
            raise ValueError("Public registration policy cannot be null.")

        return self


class InstanceSettingsResponse(BaseModel):
    """Complete instance settings visible to administrators."""

    model_config = ConfigDict(from_attributes=True)

    instance_name: str
    instance_description: str | None
    allow_public_registration: bool
    created_at: AwareDatetime
    updated_at: AwareDatetime


class PublicInstanceInfoResponse(BaseModel):
    """Public instance information available before authentication."""

    instance_name: str
    instance_description: str | None
    registration_enabled: bool