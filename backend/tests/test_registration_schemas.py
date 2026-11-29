"""Validation and security tests for public registration contracts."""

import json
from uuid import uuid4

import pytest
from pydantic import SecretStr, ValidationError

from app.models.user import User
from app.schemas.registration import (
    RegistrationRequest,
    RegistrationResponse,
)


TEST_PASSWORD = "strong-test-password-123"


def valid_payload() -> dict[str, object]:
    return {
        "username": "traveluser",
        "email": "traveler@example.com",
        "display_name": "Travel User",
        "password": TEST_PASSWORD,
    }


def test_registration_accepts_valid_payload() -> None:
    data = RegistrationRequest(**valid_payload())

    assert data.username == "traveluser"
    assert data.email == "traveler@example.com"
    assert data.display_name == "Travel User"

    assert isinstance(data.password, SecretStr)
    assert data.password.get_secret_value() == TEST_PASSWORD


def test_registration_accepts_minimal_payload() -> None:
    data = RegistrationRequest(
        username="traveluser",
        password=TEST_PASSWORD,
    )

    assert data.username == "traveluser"
    assert data.email is None
    assert data.display_name is None


def test_registration_normalizes_identity_fields() -> None:
    data = RegistrationRequest(
        username=" TravelUser ",
        email=" TRAVELER@EXAMPLE.COM ",
        display_name=" Travel User ",
        password=TEST_PASSWORD,
    )

    assert data.username == "traveluser"
    assert data.email == "traveler@example.com"
    assert data.display_name == "Travel User"


@pytest.mark.parametrize(
    "value",
    [None, "", "   ", "\t\n"],
)
def test_registration_normalizes_empty_email(
    value: str | None,
) -> None:
    data = RegistrationRequest(
        username="traveluser",
        email=value,
        password=TEST_PASSWORD,
    )

    assert data.email is None


@pytest.mark.parametrize(
    "value",
    [None, "", "   ", "\t\n"],
)
def test_registration_normalizes_empty_display_name(
    value: str | None,
) -> None:
    data = RegistrationRequest(
        username="traveluser",
        display_name=value,
        password=TEST_PASSWORD,
    )

    assert data.display_name is None


@pytest.mark.parametrize(
    "username",
    [
        "abc",
        "a" * 32,
        "travel_user",
        "travel123",
        "123",
        "user_123",
    ],
)
def test_registration_accepts_valid_usernames(
    username: str,
) -> None:
    data = RegistrationRequest(
        username=username,
        password=TEST_PASSWORD,
    )

    assert data.username == username


@pytest.mark.parametrize(
    "username",
    [
        "",
        "  ",
        "ab",
        "a" * 33,
        "travel user",
        "travel-user",
        "travel.user",
        "travel@example.com",
        "traveler!",
        "gonçalo",
        "旅行者",
        "user\nname",
        "user\tname",
        None,
        123,
        True,
    ],
)
def test_registration_rejects_invalid_usernames(
    username: object,
) -> None:
    payload = valid_payload()
    payload["username"] = username

    with pytest.raises(ValidationError):
        RegistrationRequest(**payload)


@pytest.mark.parametrize(
    "email",
    [
        "invalid",
        "@example.com",
        "user@",
        "user@example",
        "a" * 309 + "@example.com",
        123,
        True,
    ],
)
def test_registration_rejects_invalid_emails(
    email: object,
) -> None:
    payload = valid_payload()
    payload["email"] = email

    with pytest.raises(ValidationError):
        RegistrationRequest(**payload)


def test_registration_accepts_maximum_email_length() -> None:
    email = "a" * 308 + "@example.com"

    assert len(email) == 320

    data = RegistrationRequest(
        username="traveluser",
        email=email,
        password=TEST_PASSWORD,
    )

    assert data.email == email


@pytest.mark.parametrize(
    "display_name",
    [
        "a" * 101,
        123,
        True,
    ],
)
def test_registration_rejects_invalid_display_names(
    display_name: object,
) -> None:
    payload = valid_payload()
    payload["display_name"] = display_name

    with pytest.raises(ValidationError):
        RegistrationRequest(**payload)


@pytest.mark.parametrize(
    "display_name",
    [
        "a",
        "a" * 100,
        "Gonçalo",
        "旅行者",
        "Travel User 🌍",
    ],
)
def test_registration_accepts_valid_display_names(
    display_name: str,
) -> None:
    data = RegistrationRequest(
        username="traveluser",
        display_name=display_name,
        password=TEST_PASSWORD,
    )

    assert data.display_name == display_name


@pytest.mark.parametrize(
    "password",
    [
        "",
        "a" * 11,
        "a" * 1025,
        None,
        123456789012,
        True,
    ],
)
def test_registration_rejects_invalid_passwords(
    password: object,
) -> None:
    payload = valid_payload()
    payload["password"] = password

    with pytest.raises(ValidationError):
        RegistrationRequest(**payload)


@pytest.mark.parametrize(
    "password",
    [
        "a" * 12,
        "a" * 1024,
        "password-with-symbols!@#$%",
        "  password-with-spaces  ",
        "contraseña-segura-123",
    ],
)
def test_registration_preserves_valid_passwords(
    password: str,
) -> None:
    data = RegistrationRequest(
        username="traveluser",
        password=password,
    )

    assert data.password.get_secret_value() == password


@pytest.mark.parametrize(
    "field",
    [
        "username",
        "password",
    ],
)
def test_registration_rejects_missing_required_fields(
    field: str,
) -> None:
    payload = valid_payload()
    del payload[field]

    with pytest.raises(ValidationError):
        RegistrationRequest(**payload)


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("is_admin", True),
        ("is_admin", False),
        ("is_active", True),
        ("is_active", False),
        ("role", "administrator"),
        ("permissions", ["admin"]),
        ("password_hash", "injected-hash"),
        ("id", str(uuid4())),
        ("created_at", "2020-01-01T00:00:00Z"),
        ("updated_at", "2020-01-01T00:00:00Z"),
        ("session_id", str(uuid4())),
        ("access_token", "injected-token"),
        ("confirm_password", TEST_PASSWORD),
        ("registration_enabled", True),
        ("allow_public_registration", True),
        ("unknown_field", "unexpected"),
    ],
)
def test_registration_rejects_unknown_and_privileged_fields(
    field: str,
    value: object,
) -> None:
    payload = valid_payload()
    payload[field] = value

    with pytest.raises(ValidationError) as captured:
        RegistrationRequest(**payload)

    assert any(
        error["type"] == "extra_forbidden" and error["loc"] == (field,)
        for error in captured.value.errors()
    )


def test_registration_password_is_masked_in_representation() -> None:
    data = RegistrationRequest(**valid_payload())

    assert TEST_PASSWORD not in repr(data)
    assert TEST_PASSWORD not in str(data)
    assert TEST_PASSWORD not in repr(data.password)


def test_registration_password_is_masked_in_json() -> None:
    data = RegistrationRequest(**valid_payload())

    serialized = data.model_dump_json()

    assert TEST_PASSWORD not in serialized
    assert json.loads(serialized)["password"] == "**********"


def test_registration_request_schema_marks_password_as_write_only() -> None:
    schema = RegistrationRequest.model_json_schema()

    password_schema = schema["properties"]["password"]

    assert password_schema["writeOnly"] is True
    assert password_schema["format"] == "password"
    assert password_schema["minLength"] == 12
    assert password_schema["maxLength"] == 1024


def test_registration_request_schema_exposes_only_allowed_fields() -> None:
    schema = RegistrationRequest.model_json_schema()

    assert set(schema["properties"]) == {
        "username",
        "email",
        "display_name",
        "password",
    }

    assert set(schema["required"]) == {
        "username",
        "password",
    }

    assert schema["additionalProperties"] is False


@pytest.mark.parametrize(
    "display_name",
    ["Travel User", None],
)
def test_registration_response_can_be_built_from_user(
    display_name: str | None,
) -> None:
    user_id = uuid4()

    user = User(
        id=user_id,
        username="traveluser",
        email="traveler@example.com",
        display_name=display_name,
        password_hash="internal-password-hash",
        is_active=True,
        is_admin=False,
    )

    response = RegistrationResponse.model_validate(user)

    assert response.id == user_id
    assert response.username == "traveluser"
    assert response.display_name == display_name


def test_registration_response_exposes_only_public_fields() -> None:
    user = User(
        id=uuid4(),
        username="traveluser",
        email="private@example.com",
        display_name="Travel User",
        password_hash="internal-password-hash",
        is_active=True,
        is_admin=False,
    )

    response = RegistrationResponse.model_validate(user)

    payload = response.model_dump(mode="json")

    assert payload == {
        "id": str(user.id),
        "username": "traveluser",
        "display_name": "Travel User",
    }

    serialized = response.model_dump_json()

    assert "private@example.com" not in serialized
    assert "internal-password-hash" not in serialized


def test_registration_response_schema_exposes_only_public_fields() -> None:
    schema = RegistrationResponse.model_json_schema()

    assert set(schema["properties"]) == {
        "id",
        "username",
        "display_name",
    }

    assert set(schema["required"]) == {
        "id",
        "username",
        "display_name",
    }
