"""Tests for continent assignment API schemas."""

import pytest
from pydantic import ValidationError

from app.schemas.continent_assignments import (
    ContinentAssignmentResponse,
    ContinentAssignmentsResponse,
    ContinentAssignmentUpdateRequest,
)
from app.services.user_continent_assignments import ContinentAssignment


def test_update_request_accepts_continent() -> None:
    request = ContinentAssignmentUpdateRequest.model_validate({"continent": "Europe"})

    assert request.continent == "Europe"


@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"continent": None},
        {"continent": ""},
        {"continent": 123},
        {"continent": "Europe", "user_id": "another-user"},
    ],
)
def test_update_request_rejects_invalid_payload(
    payload: dict,
) -> None:
    with pytest.raises(ValidationError):
        ContinentAssignmentUpdateRequest.model_validate(payload)


def test_response_serializes_service_result() -> None:
    assignment = ContinentAssignment(
        country_code="TR",
        country_name="Türkiye",
        default_continent="Asia",
        effective_continent="Europe",
        allowed_continents=("Asia", "Europe"),
        is_overridden=True,
    )

    response = ContinentAssignmentResponse.model_validate(assignment)

    assert response.model_dump(mode="json") == {
        "country_code": "TR",
        "country_name": "Türkiye",
        "default_continent": "Asia",
        "effective_continent": "Europe",
        "allowed_continents": ["Asia", "Europe"],
        "is_overridden": True,
    }


def test_list_response_serializes_assignments() -> None:
    assignment = ContinentAssignment(
        country_code="TR",
        country_name="Türkiye",
        default_continent="Asia",
        effective_continent="Asia",
        allowed_continents=("Asia", "Europe"),
        is_overridden=False,
    )

    response = ContinentAssignmentsResponse(
        items=[
            ContinentAssignmentResponse.model_validate(assignment),
        ]
    )

    assert len(response.items) == 1
    assert response.items[0].is_overridden is False
