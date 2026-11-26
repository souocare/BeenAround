"""Rules for user-configurable country continent assignments."""

from types import MappingProxyType
from typing import Final

CONTINENT_ASSIGNMENT_OPTIONS: Final = MappingProxyType(
    {
        "AM": frozenset({"Asia", "Europe"}),
        "AZ": frozenset({"Asia", "Europe"}),
        "CY": frozenset({"Asia", "Europe"}),
        "EG": frozenset({"Africa", "Asia"}),
        "GE": frozenset({"Asia", "Europe"}),
        "KZ": frozenset({"Asia", "Europe"}),
        "RU": frozenset({"Asia", "Europe"}),
        "TR": frozenset({"Asia", "Europe"}),
    }
)


class ContinentAssignmentError(ValueError):
    """A requested continent assignment violates geographic policy."""


def get_allowed_continents(country_code: str) -> frozenset[str]:
    """Return the allowed continents for a configurable country."""

    return CONTINENT_ASSIGNMENT_OPTIONS.get(
        country_code,
        frozenset(),
    )


def validate_continent_assignment(
    *,
    country_code: str,
    continent: str,
) -> None:
    """Validate a requested assignment against the central policy."""

    allowed = get_allowed_continents(country_code)

    if not allowed:
        raise ContinentAssignmentError(
            f"Country {country_code} does not support continent overrides."
        )

    if continent not in allowed:
        raise ContinentAssignmentError(
            f"Continent {continent} is not allowed for country {country_code}."
        )
