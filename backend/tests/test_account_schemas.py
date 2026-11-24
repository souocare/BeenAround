from uuid import uuid4

import pytest
from pydantic import ValidationError

from app.schemas.account import (
    AccountResponse,
    AccountUpdateRequest,
    PasswordChangeRequest,
)
from app.schemas.setup import SetupRequest


def test_empty_account_update_is_valid() -> None:
    request = AccountUpdateRequest()

    assert request.model_dump(exclude_unset=True) == {}


def test_username_is_normalized() -> None:
    request = AccountUpdateRequest(username="  Goncalo_123  ")

    assert request.username == "goncalo_123"


@pytest.mark.parametrize(
    "username",
    [
        None,
        "",
        "ab",
        "invalid username",
        "invalid!",
        "a" * 33,
    ],
)
def test_invalid_username_is_rejected(username: str | None) -> None:
    with pytest.raises(ValidationError):
        AccountUpdateRequest(username=username)


def test_display_name_is_normalized() -> None:
    request = AccountUpdateRequest(
        display_name="  Gonçalo Fonseca  ",
    )

    assert request.display_name == "Gonçalo Fonseca"


@pytest.mark.parametrize(
    "display_name",
    [
        None,
        "",
        "   ",
    ],
)
def test_display_name_can_be_cleared(
    display_name: str | None,
) -> None:
    request = AccountUpdateRequest(display_name=display_name)

    assert request.display_name is None

    assert request.model_dump(exclude_unset=True) == {
        "display_name": None,
    }


def test_display_name_maximum_length() -> None:
    with pytest.raises(ValidationError):
        AccountUpdateRequest(display_name="a" * 101)


def test_email_is_normalized() -> None:
    request = AccountUpdateRequest(
        email="  GONCALO@EXAMPLE.COM  ",
    )

    assert request.email == "goncalo@example.com"


@pytest.mark.parametrize(
    "email",
    [
        None,
        "",
        "   ",
    ],
)
def test_email_can_be_cleared(email: str | None) -> None:
    request = AccountUpdateRequest(email=email)

    assert request.email is None

    assert request.model_dump(exclude_unset=True) == {
        "email": None,
    }


@pytest.mark.parametrize(
    "email",
    [
        "invalid",
        "missing-domain@",
        "@example.com",
        "user@example",
    ],
)
def test_invalid_email_is_rejected(email: str) -> None:
    with pytest.raises(ValidationError):
        AccountUpdateRequest(email=email)


def test_omitted_fields_are_not_updated() -> None:
    request = AccountUpdateRequest(
        display_name="New Name",
    )

    assert request.model_dump(exclude_unset=True) == {
        "display_name": "New Name",
    }


def test_account_update_rejects_administrative_fields() -> None:
    with pytest.raises(ValidationError):
        AccountUpdateRequest.model_validate(
            {
                "is_admin": True,
            }
        )

    with pytest.raises(ValidationError):
        AccountUpdateRequest.model_validate(
            {
                "is_active": False,
            }
        )


def test_account_response_contains_only_public_fields() -> None:
    response = AccountResponse(
        id=uuid4(),
        username="goncalo",
        display_name=None,
        email=None,
        is_admin=False,
    )

    body = response.model_dump(mode="json")

    assert body["username"] == "goncalo"
    assert body["display_name"] is None
    assert body["email"] is None
    assert body["is_admin"] is False

    assert "password_hash" not in body
    assert "is_active" not in body


def test_setup_preserves_existing_normalization() -> None:
    request = SetupRequest(
        username="  GONCALO  ",
        email="  GONCALO@EXAMPLE.COM  ",
        display_name="  Gonçalo  ",
        password="a-strong-test-password-123",
    )

    assert request.username == "goncalo"
    assert request.email == "goncalo@example.com"
    assert request.display_name == "Gonçalo"


def test_setup_still_requires_display_name() -> None:
    with pytest.raises(ValidationError):
        SetupRequest(
            username="goncalo",
            email=None,
            display_name="   ",
            password="a-strong-test-password-123",
        )


def test_password_change_accepts_valid_passwords() -> None:
    request = PasswordChangeRequest(
        current_password="current-password-123",
        new_password="new-password-456",
    )

    assert request.current_password.get_secret_value() == "current-password-123"

    assert request.new_password.get_secret_value() == "new-password-456"


@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"new_password": "new-password-123"},
        {"current_password": "current-password-123"},
        {
            "current_password": "",
            "new_password": "new-password-123",
        },
        {
            "current_password": "current-password-123",
            "new_password": "short",
        },
        {
            "current_password": "current-password-123",
            "new_password": "",
        },
        {
            "current_password": "current-password-123",
            "new_password": "a" * 1025,
        },
        {
            "current_password": "a" * 1025,
            "new_password": "new-password-123",
        },
    ],
)
def test_password_change_rejects_invalid_payload(
    payload: dict,
) -> None:
    with pytest.raises(ValidationError):
        PasswordChangeRequest.model_validate(payload)


def test_password_change_rejects_unknown_fields() -> None:
    with pytest.raises(ValidationError):
        PasswordChangeRequest.model_validate(
            {
                "current_password": "current-password-123",
                "new_password": "new-password-456",
                "user_id": "another-user",
            }
        )


def test_password_change_preserves_whitespace() -> None:
    request = PasswordChangeRequest(
        current_password="  current-password-123  ",
        new_password="  new-password-456  ",
    )

    assert request.current_password.get_secret_value() == ("  current-password-123  ")

    assert request.new_password.get_secret_value() == ("  new-password-456  ")


def test_password_change_masks_passwords_in_repr() -> None:
    request = PasswordChangeRequest(
        current_password="current-password-123",
        new_password="new-password-456",
    )

    representation = repr(request)

    assert "current-password-123" not in representation
    assert "new-password-456" not in representation


def test_password_change_does_not_modify_account_fields() -> None:
    with pytest.raises(ValidationError):
        PasswordChangeRequest.model_validate(
            {
                "current_password": "current-password-123",
                "new_password": "new-password-456",
                "is_admin": True,
            }
        )


def test_password_change_can_parse_identical_passwords() -> None:
    """Password reuse is checked after verifying the current credential."""

    request = PasswordChangeRequest(
        current_password="same-password-123",
        new_password="same-password-123",
    )

    assert request.current_password.get_secret_value() == request.new_password.get_secret_value()
