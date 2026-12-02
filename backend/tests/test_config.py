"""Tests for deployment configuration validation."""

import pytest
from pydantic import ValidationError

from app.core.config import Settings


@pytest.fixture
def production_config():
    return {
        "environment": "production",
        "debug": False,
        "secret_key": "a" * 48,
        "public_url": "https://travel.example.com",
        "csrf_allowed_origins": [
            "https://travel.example.com",
        ],
    }


def test_valid_production_configuration(
    production_config,
) -> None:
    settings = Settings(
        _env_file=None,
        **production_config,
    )

    assert settings.environment == "production"
    assert settings.debug is False
    assert settings.csrf_allowed_origins == [
        "https://travel.example.com",
    ]


@pytest.mark.parametrize(
    "overrides",
    [
        {"debug": True},
        {"secret_key": None},
        {"secret_key": "short"},
        {"csrf_allowed_origins": []},
        {"csrf_allowed_origins": ["http://travel.example.com"]},
        {"csrf_allowed_origins": ["invalid-origin"]},
        {"public_url": "https://other.example.com"},
        {"access_token_expire_minutes": 0},
        {"session_idle_expire_days": -1},
        {"login_rate_limit_window_seconds": 0},
        {"environment": "invalid"},
    ],
)
def test_invalid_production_configuration(
    production_config,
    overrides,
) -> None:
    with pytest.raises(ValidationError):
        Settings(
            _env_file=None,
            **{**production_config, **overrides},
        )


def test_normalizes_trusted_origins() -> None:
    settings = Settings(
        _env_file=None,
        environment="development",
        public_url=None,
        csrf_allowed_origins=[
            "https://TRAVEL.example.com/",
            "https://travel.example.com:443",
        ],
    )

    assert settings.csrf_allowed_origins == [
        "https://travel.example.com",
    ]


def test_development_does_not_require_secret_key() -> None:
    settings = Settings(
        _env_file=None,
        environment="development",
        secret_key=None,
        public_url=None,
        csrf_allowed_origins=[],
    )

    assert settings.secret_key is None


def test_secret_key_is_hidden_from_settings_repr() -> None:
    secret = "private-test-secret"

    settings = Settings(
        _env_file=None,
        environment="development",
        secret_key=secret,
        public_url=None,
    )

    assert secret not in repr(settings)
