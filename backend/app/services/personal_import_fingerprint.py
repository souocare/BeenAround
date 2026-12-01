"""Deterministic fingerprints for personal import previews."""

import hashlib
import json
from uuid import UUID

from app.schemas.personal_export import ExportPersonalData
from app.services.personal_import_references import (
    ResolvedCatalogReferences,
)


IMPORT_STRATEGY_VERSION = 1


def build_import_fingerprint(
    *,
    user_id: UUID,
    content: bytes,
    existing: ExportPersonalData,
    references: ResolvedCatalogReferences,
    include_preferences: bool,
) -> str:
    """Bind an import preview to its source and destination snapshot."""

    existing_data = existing.model_dump(
        mode="json",
    )

    if not include_preferences:
        existing_data.pop("preferences")
        existing_data.pop("continent_overrides")

    payload = {
        "strategy_version": IMPORT_STRATEGY_VERSION,
        "user_id": str(user_id),
        "document_sha256": hashlib.sha256(content).hexdigest(),
        "include_preferences": include_preferences,
        "existing": existing_data,
        "references": {
            "countries": references.countries,
            "cities": references.cities,
            "airports": references.airports,
            "airlines": references.airlines,
        },
    }

    serialized = json.dumps(
        payload,
        sort_keys=True,
        separators=(",", ":"),
        ensure_ascii=True,
        allow_nan=False,
    )

    return hashlib.sha256(
        serialized.encode("utf-8"),
    ).hexdigest()
