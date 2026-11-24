from uuid import uuid4

import pytest
from pydantic import ValidationError

from app.schemas.account import AccountResponse, AccountUpdateRequest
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
