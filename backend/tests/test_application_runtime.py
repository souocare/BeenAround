"""Tests for application metadata and runtime initialization."""

from datetime import UTC, datetime
from time import monotonic

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.version import get_application_version
from app.main import create_app


def test_application_uses_resolved_version() -> None:
    app = create_app()

    assert app.version == get_application_version()


def test_openapi_exposes_application_version() -> None:
    app = create_app()

    with TestClient(app) as client:
        response = client.get("/openapi.json")

    assert response.status_code == 200
    assert response.json()["info"]["version"] == get_application_version()


def test_application_uses_custom_settings() -> None:
    settings = Settings(
        _env_file=None,
        app_name="Test BeenAround",
        environment="testing",
    )

    app = create_app(settings=settings)

    assert app.state.settings is settings
    assert app.state.settings.environment == "testing"
    assert app.title == "Test BeenAround API"


def test_lifespan_records_utc_start_time() -> None:
    app = create_app()

    before = datetime.now(UTC)

    with TestClient(app):
        started_at = app.state.started_at

        assert started_at.tzinfo is not None
        assert started_at.utcoffset() == UTC.utcoffset(started_at)
        assert before <= started_at <= datetime.now(UTC)


def test_lifespan_records_monotonic_start_time() -> None:
    app = create_app()

    before = monotonic()

    with TestClient(app):
        assert before <= app.state.started_monotonic <= monotonic()


def test_lifespan_initializes_runtime_for_each_start(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    app = create_app()

    monotonic_values = iter([100.0, 200.0])

    monkeypatch.setattr(
        "app.main.monotonic",
        lambda: next(monotonic_values),
    )

    with TestClient(app):
        assert app.state.started_monotonic == 100.0

    with TestClient(app):
        assert app.state.started_monotonic == 200.0


def test_application_instances_keep_independent_settings() -> None:
    first_settings = Settings(
        _env_file=None,
        app_name="First Instance",
    )

    second_settings = Settings(
        _env_file=None,
        app_name="Second Instance",
    )

    first_app = create_app(settings=first_settings)
    second_app = create_app(settings=second_settings)

    assert first_app.state.settings is first_settings
    assert second_app.state.settings is second_settings
    assert first_app.title == "First Instance API"
    assert second_app.title == "Second Instance API"
