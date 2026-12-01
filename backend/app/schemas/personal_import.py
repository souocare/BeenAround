"""Input contracts and parsing for native personal data imports."""

import json
from typing import Any

from pydantic import ValidationError

from app.schemas.personal_export import (
    PERSONAL_EXPORT_FORMAT,
    PERSONAL_EXPORT_SCHEMA_VERSION,
    PersonalExport,
)


MAX_IMPORT_BYTES = 20 * 1024 * 1024
MAX_IMPORT_PERSONAL_RECORDS = 50_000
MAX_IMPORT_ASSOCIATIONS = 100_000
MAX_IMPORT_REFERENCE_RECORDS = 100_000
MAX_IMPORT_RESIDENCES = 500


class PersonalImportDocumentError(ValueError):
    """The supplied personal import document is invalid."""


def _reject_duplicate_keys(
    pairs: list[tuple[str, Any]],
) -> dict[str, Any]:
    """Reject ambiguous JSON objects containing duplicate properties."""

    result: dict[str, Any] = {}

    for key, value in pairs:
        if key in result:
            raise PersonalImportDocumentError(
                "The import document contains duplicate JSON properties."
            )

        result[key] = value

    return result


def _reject_non_finite_constant(value: str) -> None:
    """Reject non-standard JSON numeric constants."""

    raise PersonalImportDocumentError("The import document contains invalid numeric values.")


def _validate_document_limits(
    document: PersonalExport,
) -> None:
    """Limit the amount of data processed by a single import."""

    data = document.data
    references = document.reference_data
    associations = data.trip_associations

    personal_record_count = sum(
        (
            len(data.country_visits),
            len(data.city_visits),
            len(data.flights),
            len(data.trips),
            len(data.residences),
            len(data.wishlist_entries),
            len(data.continent_overrides),
        )
    )

    association_count = sum(
        (
            len(associations.country_visits),
            len(associations.city_visits),
            len(associations.flights),
        )
    )

    reference_record_count = sum(
        (
            len(references.countries),
            len(references.cities),
            len(references.airports),
            len(references.airlines),
        )
    )

    if personal_record_count > MAX_IMPORT_PERSONAL_RECORDS:
        raise PersonalImportDocumentError("The import document contains too many personal records.")

    if association_count > MAX_IMPORT_ASSOCIATIONS:
        raise PersonalImportDocumentError(
            "The import document contains too many trip associations."
        )

    if reference_record_count > MAX_IMPORT_REFERENCE_RECORDS:
        raise PersonalImportDocumentError(
            "The import document contains too many reference records."
        )
    if len(data.residences) > MAX_IMPORT_RESIDENCES:
        raise PersonalImportDocumentError("The import document contains too many residences.")


def parse_personal_import(
    content: bytes,
) -> PersonalExport:
    """Parse and validate a native BeenAround import document.

    The document is treated as untrusted input. Parsing does not access
    the database or modify any application state.
    """

    if not content:
        raise PersonalImportDocumentError("The import document is empty.")

    if len(content) > MAX_IMPORT_BYTES:
        raise PersonalImportDocumentError("The import document exceeds the maximum supported size.")

    try:
        decoded = content.decode("utf-8")

        payload = json.loads(
            decoded,
            object_pairs_hook=_reject_duplicate_keys,
            parse_constant=_reject_non_finite_constant,
        )
    except PersonalImportDocumentError:
        raise
    except (ValueError, RecursionError):
        raise PersonalImportDocumentError("The import document is not valid UTF-8 JSON.") from None

    if not isinstance(payload, dict):
        raise PersonalImportDocumentError("The import document must contain a JSON object.")

    if payload.get("format") != PERSONAL_EXPORT_FORMAT:
        raise PersonalImportDocumentError("Unsupported personal import format.")

    version = payload.get("schema_version")

    if type(version) is not int or version != PERSONAL_EXPORT_SCHEMA_VERSION:
        raise PersonalImportDocumentError("Unsupported personal import schema version.")

    try:
        document = PersonalExport.model_validate_json(
            content,
            strict=True,
        )
    except ValidationError:
        raise PersonalImportDocumentError(
            "The import document does not match the supported schema."
        ) from None

    _validate_document_limits(document)

    return document
