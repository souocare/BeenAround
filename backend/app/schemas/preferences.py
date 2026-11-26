"""API schemas for authenticated user preferences."""

from pydantic import BaseModel, ConfigDict, model_validator

from app.models.user_preferences import (
    AppearancePreference,
    CountryCountingSystem,
    DistanceUnit,
    LanguagePreference,
)


class UserPreferencesResponse(BaseModel):
    """Effective preferences belonging to the authenticated user."""

    model_config = ConfigDict(from_attributes=True)

    appearance: AppearancePreference
    language: LanguagePreference
    distance_unit: DistanceUnit
    country_counting_system: CountryCountingSystem


class UserPreferencesUpdateRequest(BaseModel):
    """Partial update of authenticated user preferences."""

    model_config = ConfigDict(extra="forbid")

    appearance: AppearancePreference | None = None
    language: LanguagePreference | None = None
    distance_unit: DistanceUnit | None = None
    country_counting_system: CountryCountingSystem | None = None

    @model_validator(mode="after")
    def reject_explicit_nulls(self) -> "UserPreferencesUpdateRequest":
        """Reject null values while allowing omitted fields."""

        for field_name in self.model_fields_set:
            if getattr(self, field_name) is None:
                raise ValueError(f"{field_name} cannot be null.")

        return self

    def changes(self) -> dict[str, str]:
        """Return only explicitly supplied validated preferences."""

        return {
            field_name: value.value
            for field_name in self.model_fields_set
            if (value := getattr(self, field_name)) is not None
        }
