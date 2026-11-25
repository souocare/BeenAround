"""Tests for country counting preference values."""

import pytest

from app.models.user_preferences import CountryCountingSystem


def test_country_counting_system_values() -> None:
    assert CountryCountingSystem.UN_195.value == "un195"
    assert CountryCountingSystem.UN_197.value == "un197"
    assert CountryCountingSystem.ALL_TERRITORIES.value == "all_territories"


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
    assert CountryCountingSystem(value).value == value


@pytest.mark.parametrize(
    "value",
    [
        "",
        "UN195",
        "un_195",
        "197",
        "all",
        "iso249",
    ],
)
def test_country_counting_system_rejects_unknown_values(
    value: str,
) -> None:
    with pytest.raises(ValueError):
        CountryCountingSystem(value)
