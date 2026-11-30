"""Tests for defensive registration validation error sanitization."""

import pytest
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.testclient import TestClient

from app.api.registration_route import RegistrationRoute


@pytest.mark.parametrize(
    "error_type",
    [
        "unknown-sensitive-error-type",
        None,
        123,
        ["sensitive-error-type"],
    ],
)
def test_registration_route_sanitizes_unknown_error_types(
    error_type: object,
) -> None:
    app = FastAPI()
    app.router.route_class = RegistrationRoute

    @app.post("/register")
    async def register(request: Request) -> None:
        raise RequestValidationError(
            [
                {
                    "type": error_type,
                    "loc": ("body", "password"),
                    "msg": "Sensitive validation message",
                    "input": "Sensitive password",
                    "ctx": {
                        "error": "Sensitive context",
                    },
                },
            ],
        )

    with TestClient(app) as client:
        response = client.post("/register")

    assert response.status_code == 422

    assert response.json() == {
        "detail": [
            {
                "type": "value_error",
                "loc": ["body", "password"],
                "msg": "Invalid value.",
            },
        ],
    }

    assert response.headers["cache-control"] == "no-store"
    assert "Sensitive" not in response.text
    assert "sensitive-error-type" not in response.text


@pytest.mark.parametrize(
    "location",
    [
        None,
        "sensitive-location",
        (),
        ("query", "password"),
        ("body",),
        ("body", 123),
        ("body", "unknown-sensitive-field"),
        ("body", "password", "sensitive-nested-location"),
    ],
)
def test_registration_route_sanitizes_unknown_error_locations(
    location: object,
) -> None:
    app = FastAPI()
    app.router.route_class = RegistrationRoute

    @app.post("/register")
    async def register(request: Request) -> None:
        raise RequestValidationError(
            [
                {
                    "type": "value_error",
                    "loc": location,
                    "msg": "Sensitive validation message",
                    "input": "Sensitive input",
                },
            ],
        )

    with TestClient(app) as client:
        response = client.post("/register")

    assert response.status_code == 422

    assert response.json() == {
        "detail": [
            {
                "type": "value_error",
                "loc": ["body"],
                "msg": "Invalid value.",
            },
        ],
    }

    assert response.headers["cache-control"] == "no-store"
    assert "Sensitive" not in response.text
    assert "sensitive-" not in response.text
