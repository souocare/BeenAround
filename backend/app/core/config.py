from functools import lru_cache
from pathlib import Path
from typing import Literal, Self

from pydantic import Field, HttpUrl, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

from app.core.csrf import normalize_origin

BACKEND_DIR = Path(__file__).resolve().parents[2]
PROJECT_DIR = BACKEND_DIR.parent
DATA_DIR = BACKEND_DIR / "data"


def default_database_url() -> str:
    return f"sqlite:///{DATA_DIR / 'beenaround.db'}"


class Settings(BaseSettings):
    app_name: str = "BeenAround"

    environment: Literal[
        "development",
        "testing",
        "production",
    ] = "development"

    debug: bool = False

    log_level: Literal[
        "critical",
        "error",
        "warning",
        "info",
        "debug",
    ] = "info"

    # Authentication
    secret_key: str | None = Field(
        default=None,
        repr=False,
    )

    access_token_expire_minutes: int = Field(
        default=15,
        gt=0,
    )

    session_idle_expire_days: int = Field(
        default=30,
        gt=0,
    )

    # Database
    database_url: str = default_database_url()

    # Network and security
    public_url: HttpUrl | None = None

    csrf_allowed_origins: list[str] = Field(
        default_factory=list,
    )
    cors_allowed_origins: list[str] = Field(
        default_factory=list,
    )

    # Login rate limiting
    login_rate_limit_window_seconds: int = Field(
        default=900,
        gt=0,
    )

    login_rate_limit_ip_attempts: int = Field(
        default=20,
        gt=0,
    )

    login_rate_limit_identifier_attempts: int = Field(
        default=10,
        gt=0,
    )

    # Instance operator and legal information
    operator_name: str | None = Field(
        default=None,
        max_length=200,
    )

    privacy_contact_email: str | None = Field(
        default=None,
        max_length=320,
    )

    privacy_policy_url: HttpUrl | None = None
    terms_of_use_url: HttpUrl | None = None

    model_config = SettingsConfigDict(
        env_file=PROJECT_DIR / ".env",
        env_prefix="BEENAROUND_",
        env_file_encoding="utf-8",
        env_ignore_empty=True,
        case_sensitive=False,
        extra="ignore",
        hide_input_in_errors=True,
    )

    @field_validator(
        "operator_name",
        "privacy_contact_email",
        mode="before",
    )
    @classmethod
    def normalize_optional_text(
        cls,
        value: object,
    ) -> object:
        if isinstance(value, str):
            return value.strip() or None

        return value

    @field_validator(
        "csrf_allowed_origins",
        "cors_allowed_origins",
    )
    @classmethod
    def validate_allowed_origins(
        cls,
        values: list[str],
    ) -> list[str]:
        normalized_origins: list[str] = []

        for value in values:
            normalized = normalize_origin(value)

            if normalized is None:
                raise ValueError("Allowed origins must be valid HTTP(S) origins.")

            if normalized not in normalized_origins:
                normalized_origins.append(normalized)

        return normalized_origins

    @field_validator("public_url")
    @classmethod
    def validate_public_url(
        cls,
        value: HttpUrl | None,
    ) -> HttpUrl | None:
        if value is not None and normalize_origin(str(value)) is None:
            raise ValueError("Public URL must contain only an HTTP(S) origin.")

        return value

    @model_validator(mode="after")
    def validate_production_configuration(self) -> Self:
        if self.environment != "production":
            return self

        if self.debug:
            raise ValueError("Debug mode must be disabled in production.")

        if not self.secret_key or len(self.secret_key.encode("utf-8")) < 32:
            raise ValueError("Production requires a secret key of at least 32 bytes.")

        if not self.csrf_allowed_origins:
            raise ValueError("Production requires at least one trusted CSRF origin.")

        if any(not origin.startswith("https://") for origin in self.csrf_allowed_origins):
            raise ValueError("Production CSRF origins must use HTTPS.")

        if self.public_url is not None:
            origin = normalize_origin(str(self.public_url))

            if origin not in self.csrf_allowed_origins:
                raise ValueError("Public URL must be included in the trusted CSRF origins.")

        if self.cors_allowed_origins:
            raise ValueError("Cross-origin access is not supported in production.")

        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
