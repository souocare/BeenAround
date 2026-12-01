"""Translate imported catalog references to destination identities."""

from app.schemas.personal_export import ExportPersonalData
from app.services.personal_import_references import CatalogResolutionResult


def remap_personal_import(
    data: ExportPersonalData,
    resolution: CatalogResolutionResult,
    *,
    include_preferences: bool = False,
) -> ExportPersonalData:
    """Return personal data using destination catalog identities.

    Portable personal identities and personal relationships are
    preserved. The source document is not modified.
    """

    if not resolution.is_resolved:
        raise ValueError("Cannot remap unresolved catalog references.")

    references = resolution.references

    country_visits = [
        record.model_copy(
            update={
                "country_code": references.countries[record.country_code],
            }
        )
        for record in data.country_visits
    ]

    city_visits = [
        record.model_copy(
            update={
                "city_id": references.cities[record.city_id],
            }
        )
        for record in data.city_visits
    ]

    flights = [
        record.model_copy(
            update={
                "departure_airport_id": references.airports[record.departure_airport_id],
                "arrival_airport_id": references.airports[record.arrival_airport_id],
                "airline_id": (
                    references.airlines[record.airline_id]
                    if record.airline_id is not None
                    else None
                ),
            }
        )
        for record in data.flights
    ]

    residences = [
        record.model_copy(
            update={
                "country_code": references.countries[record.country_code],
                "city_id": (
                    references.cities[record.city_id] if record.city_id is not None else None
                ),
            }
        )
        for record in data.residences
    ]

    wishlist_entries = [
        record.model_copy(
            update={
                "country_code": (
                    references.countries[record.country_code]
                    if record.country_code is not None
                    else None
                ),
                "city_id": (
                    references.cities[record.city_id] if record.city_id is not None else None
                ),
            }
        )
        for record in data.wishlist_entries
    ]

    continent_overrides = (
        [
            record.model_copy(
                update={
                    "country_code": references.countries[record.country_code],
                }
            )
            for record in data.continent_overrides
        ]
        if include_preferences
        else []
    )

    return data.model_copy(
        update={
            "country_visits": country_visits,
            "city_visits": city_visits,
            "flights": flights,
            "residences": residences,
            "wishlist_entries": wishlist_entries,
            "continent_overrides": continent_overrides,
        }
    )
