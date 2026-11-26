"""Tests for user preferences API schemas."""

import pytest
from pydantic import ValidationError

from app.schemas.preferences import UserPreferencesUpdateRequest


def test_empty_patch_is_allowed() -> None:
    request = UserPreferencesUpdateRequest.model_validate({})

    assert request.changes() == {}


def test_partial_patch_contains_only_supplied_fields() -> None:
    request = UserPreferencesUpdateRequest.model_validate(
        {
            "appearance": "light",
            "distance_unit": "mi",
        }
    )

    assert request.changes() == {
        "appearance": "light",
        "distance_unit": "mi",
    }


def test_all_supported_values_are_accepted() -> None:
    for appearance in ("dark", "light", "system"):
        request = UserPreferencesUpdateRequest.model_validate({"appearance": appearance})

        assert request.changes() == {
            "appearance": appearance,
        }

    for distance_unit in ("km", "mi"):
        request = UserPreferencesUpdateRequest.model_validate({"distance_unit": distance_unit})

        assert request.changes() == {
            "distance_unit": distance_unit,
        }


def test_english_is_accepted() -> None:
    request = UserPreferencesUpdateRequest.model_validate({"language": "en"})

    assert request.changes() == {
        "language": "en",
    }


@pytest.mark.parametrize(
    ("field_name", "invalid_value"),
    [
        ("appearance", "blue"),
        ("appearance", "auto"),
        ("language", "pt"),
        ("language", "fr"),
        ("distance_unit", "miles"),
        ("distance_unit", "meters"),
    ],
)
def test_invalid_preference_values_are_rejected(
    field_name: str,
    invalid_value: str,
) -> None:
    with pytest.raises(ValidationError):
        UserPreferencesUpdateRequest.model_validate({field_name: invalid_value})


@pytest.mark.parametrize(
    "field_name",
    [
        "appearance",
        "language",
        "distance_unit",
    ],
)
def test_explicit_null_is_rejected(field_name: str) -> None:
    with pytest.raises(ValidationError):
        UserPreferencesUpdateRequest.model_validate({field_name: None})


def test_unknown_fields_are_rejected() -> None:
    with pytest.raises(ValidationError):
        UserPreferencesUpdateRequest.model_validate({"user_id": "another-user"})


@pytest.mark.parametrize(
    "value",
    [
        "un195",
        "un197",
        "all_territories",
    ],
)
def test_country_counting_system_accepts_supported_values(
    value: str,
) -> None:
    request = UserPreferencesUpdateRequest.model_validate({"country_counting_system": value})

    assert request.changes() == {
        "country_counting_system": value,
    }
