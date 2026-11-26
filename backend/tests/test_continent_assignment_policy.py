"""Tests for configurable continent assignment rules."""

import pytest
import json
from pathlib import Path

from app.services.continent_assignment_policy import (
    CONTINENT_ASSIGNMENT_OPTIONS,
    ContinentAssignmentError,
    get_allowed_continents,
    validate_continent_assignment,
)


@pytest.mark.parametrize(
    ("country_code", "expected"),
    [
        ("TR", frozenset({"Asia", "Europe"})),
        ("RU", frozenset({"Asia", "Europe"})),
        ("KZ", frozenset({"Asia", "Europe"})),
        ("AZ", frozenset({"Asia", "Europe"})),
        ("GE", frozenset({"Asia", "Europe"})),
        ("AM", frozenset({"Asia", "Europe"})),
        ("CY", frozenset({"Asia", "Europe"})),
        ("EG", frozenset({"Africa", "Asia"})),
    ],
)
def test_configurable_countries_have_expected_options(
    country_code: str,
    expected: frozenset[str],
) -> None:
    assert get_allowed_continents(country_code) == expected


@pytest.mark.parametrize(
    ("country_code", "continent"),
    [
        ("TR", "Europe"),
        ("TR", "Asia"),
        ("RU", "Europe"),
        ("RU", "Asia"),
        ("EG", "Africa"),
        ("EG", "Asia"),
    ],
)
def test_allowed_assignments_are_accepted(
    country_code: str,
    continent: str,
) -> None:
    validate_continent_assignment(
        country_code=country_code,
        continent=continent,
    )


@pytest.mark.parametrize(
    ("country_code", "continent"),
    [
        ("TR", "Africa"),
        ("RU", "Oceania"),
        ("EG", "Europe"),
    ],
)
def test_disallowed_continents_are_rejected(
    country_code: str,
    continent: str,
) -> None:
    with pytest.raises(ContinentAssignmentError):
        validate_continent_assignment(
            country_code=country_code,
            continent=continent,
        )


@pytest.mark.parametrize(
    "country_code",
    ["PT", "ES", "GB", "US", "ZZ", "tr", ""],
)
def test_non_configurable_countries_are_rejected(
    country_code: str,
) -> None:
    assert get_allowed_continents(country_code) == frozenset()

    with pytest.raises(ContinentAssignmentError):
        validate_continent_assignment(
            country_code=country_code,
            continent="Europe",
        )


def test_policy_cannot_be_modified() -> None:
    with pytest.raises(TypeError):
        CONTINENT_ASSIGNMENT_OPTIONS["PT"] = frozenset({"Europe"})


def test_policy_matches_versioned_country_catalog() -> None:
    catalog_path = Path(__file__).resolve().parents[1] / "app" / "data" / "countries.json"

    countries = {
        country["code"]: country for country in json.loads(catalog_path.read_text(encoding="utf-8"))
    }

    for country_code, allowed in CONTINENT_ASSIGNMENT_OPTIONS.items():
        assert country_code in countries

        default_continent = countries[country_code]["continent"]

        assert default_continent in allowed
        assert len(allowed) >= 2
