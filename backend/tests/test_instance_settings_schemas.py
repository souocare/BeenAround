"""Validation tests for instance settings API schemas."""

from datetime import UTC, datetime

import pytest
from pydantic import ValidationError

from app.schemas.instance_settings import (
    InstanceSettingsResponse,
    InstanceSettingsUpdateRequest,
    PublicInstanceInfoResponse,
)

NOW = datetime(2026, 11, 28, 12, 0, tzinfo=UTC)


def test_empty_patch_is_valid() -> None:
    request = InstanceSettingsUpdateRequest()

    assert request.model_dump(exclude_unset=True) == {}


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("BeenAround", "BeenAround"),
        ("  BeenAround  ", "BeenAround"),
        ("A", "A"),
        ("A" * 100, "A" * 100),
        ("  " + "A" * 100 + "  ", "A" * 100),
        ("As nossas viagens", "As nossas viagens"),
        ("世界旅行", "世界旅行"),
        ("Travel 🌍", "Travel 🌍"),
        ("<b>Travel</b>", "<b>Travel</b>"),
        ("\t BeenAround \n", "BeenAround"),
    ],
)
def test_valid_instance_names_are_normalized(
    value,
    expected,
) -> None:
    request = InstanceSettingsUpdateRequest(
        instance_name=value,
    )

    assert request.model_dump(exclude_unset=True) == {
        "instance_name": expected,
    }


@pytest.mark.parametrize(
    "value",
    [
        None,
        "",
        " ",
        "\t",
        "\n",
        "\u00a0",
        "A" * 101,
        "A" * 500,
        "First\nSecond",
        "First\rSecond",
        "First\r\nSecond",
        "First\tSecond",
        "First\u2028Second",
        "First\u2029Second",
        "First\x00Second",
        "First\x1bSecond",
        "First\x7fSecond",
        "First\x85Second",
        "First\x9fSecond",
        123,
        1.5,
        True,
        [],
        {},
    ],
)
def test_invalid_instance_names_are_rejected(value) -> None:
    with pytest.raises(ValidationError):
        InstanceSettingsUpdateRequest(
            instance_name=value,
        )


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        (None, None),
        ("", None),
        ("   ", None),
        ("\n\t ", None),
        ("\u00a0", None),
        ("Our travel journal.", "Our travel journal."),
        ("  Our travel journal.  ", "Our travel journal."),
        ("First\nSecond", "First\nSecond"),
        ("First\r\nSecond", "First\nSecond"),
        ("First\rSecond", "First\nSecond"),
        ("First\tSecond", "First\tSecond"),
        ("A" * 500, "A" * 500),
        ("  " + "A" * 500 + "  ", "A" * 500),
        ("As nossas aventuras 🌍", "As nossas aventuras 🌍"),
        ("世界旅行", "世界旅行"),
        ("<script>example</script>", "<script>example</script>"),
    ],
)
def test_valid_instance_descriptions_are_normalized(
    value,
    expected,
) -> None:
    request = InstanceSettingsUpdateRequest(
        instance_description=value,
    )

    assert request.model_dump(exclude_unset=True) == {
        "instance_description": expected,
    }


@pytest.mark.parametrize(
    "value",
    [
        "A" * 501,
        "A" * 1000,
        "First\x00Second",
        "First\x1bSecond",
        "First\x7fSecond",
        "First\x85Second",
        "First\x9fSecond",
        123,
        1.5,
        True,
        [],
        {},
    ],
)
def test_invalid_instance_descriptions_are_rejected(value) -> None:
    with pytest.raises(ValidationError):
        InstanceSettingsUpdateRequest(
            instance_description=value,
        )


@pytest.mark.parametrize("value", [True, False])
def test_registration_policy_accepts_booleans(value) -> None:
    request = InstanceSettingsUpdateRequest(
        allow_public_registration=value,
    )

    assert request.model_dump(exclude_unset=True) == {
        "allow_public_registration": value,
    }


@pytest.mark.parametrize(
    "value",
    [
        None,
        0,
        1,
        -1,
        0.0,
        1.0,
        "true",
        "false",
        "yes",
        "no",
        "",
        [],
        {},
    ],
)
def test_registration_policy_rejects_non_booleans(value) -> None:
    with pytest.raises(ValidationError):
        InstanceSettingsUpdateRequest(
            allow_public_registration=value,
        )


@pytest.mark.parametrize(
    "field",
    [
        "id",
        "created_at",
        "updated_at",
        "is_admin",
        "is_active",
        "database_url",
        "secret_key",
        "registration_enabled",
        "unknown_setting",
    ],
)
def test_non_editable_fields_are_rejected(field) -> None:
    with pytest.raises(ValidationError):
        InstanceSettingsUpdateRequest.model_validate(
            {field: "value"},
        )


def test_patch_can_update_all_editable_fields() -> None:
    request = InstanceSettingsUpdateRequest(
        instance_name="  Family Adventures  ",
        instance_description="  Our travel history.  ",
        allow_public_registration=True,
    )

    assert request.model_dump(exclude_unset=True) == {
        "instance_name": "Family Adventures",
        "instance_description": "Our travel history.",
        "allow_public_registration": True,
    }


def test_omitted_description_is_not_included_in_patch() -> None:
    request = InstanceSettingsUpdateRequest(
        instance_name="New name",
    )

    assert "instance_description" not in request.model_dump(
        exclude_unset=True,
    )


def test_explicit_null_description_is_included_in_patch() -> None:
    request = InstanceSettingsUpdateRequest(
        instance_description=None,
    )

    assert request.model_dump(exclude_unset=True) == {
        "instance_description": None,
    }


def test_explicit_false_registration_policy_is_preserved() -> None:
    request = InstanceSettingsUpdateRequest(
        allow_public_registration=False,
    )

    assert request.model_dump(exclude_unset=True) == {
        "allow_public_registration": False,
    }


def test_json_patch_preserves_explicit_fields() -> None:
    request = InstanceSettingsUpdateRequest.model_validate_json(
        '{"instance_description": null, "allow_public_registration": false}'
    )

    assert request.model_dump(exclude_unset=True) == {
        "instance_description": None,
        "allow_public_registration": False,
    }


@pytest.mark.parametrize("registration_policy", [True, False])
def test_administrative_response_exposes_expected_fields(
    registration_policy,
) -> None:
    response = InstanceSettingsResponse(
        instance_name="BeenAround",
        instance_description=None,
        allow_public_registration=registration_policy,
        created_at=NOW,
        updated_at=NOW,
    )

    assert response.model_dump() == {
        "instance_name": "BeenAround",
        "instance_description": None,
        "allow_public_registration": registration_policy,
        "created_at": NOW,
        "updated_at": NOW,
    }


@pytest.mark.parametrize("field", ["created_at", "updated_at"])
def test_administrative_response_requires_timezone_aware_timestamps(
    field,
) -> None:
    data = {
        "instance_name": "BeenAround",
        "instance_description": None,
        "allow_public_registration": False,
        "created_at": NOW,
        "updated_at": NOW,
    }

    data[field] = NOW.replace(tzinfo=None)

    with pytest.raises(ValidationError):
        InstanceSettingsResponse.model_validate(data)


def test_administrative_response_serializes_utc_timestamps() -> None:
    response = InstanceSettingsResponse(
        instance_name="BeenAround",
        instance_description=None,
        allow_public_registration=False,
        created_at=NOW,
        updated_at=NOW,
    )

    serialized = response.model_dump(mode="json")

    assert serialized["created_at"] == "2026-11-28T12:00:00Z"
    assert serialized["updated_at"] == "2026-11-28T12:00:00Z"


@pytest.mark.parametrize("registration_enabled", [True, False])
def test_public_response_exposes_only_public_fields(
    registration_enabled,
) -> None:
    response = PublicInstanceInfoResponse.model_validate(
        {
            "id": 1,
            "instance_name": "BeenAround",
            "instance_description": "Our travel journal.",
            "registration_enabled": registration_enabled,
            "server_version": "0.1.0",
            "api_version": "v1",
            "allow_public_registration": True,
            "created_at": NOW,
            "updated_at": NOW,
            "secret_key": "must-not-be-exposed",
            "database_url": "must-not-be-exposed",
        }
    )

    assert response.model_dump() == {
        "instance_name": "BeenAround",
        "instance_description": "Our travel journal.",
        "registration_enabled": registration_enabled,
        "server_version": "0.1.0",
        "api_version": "v1",
    }


def test_public_response_supports_missing_description() -> None:
    response = PublicInstanceInfoResponse(
        instance_name="BeenAround",
        instance_description=None,
        registration_enabled=False,
        server_version="0.1.0",
        api_version="v1",
    )

    assert response.instance_description is None


def test_public_response_requires_effective_registration_policy() -> None:
    with pytest.raises(ValidationError) as error:
        PublicInstanceInfoResponse.model_validate(
            {
                "instance_name": "BeenAround",
                "instance_description": None,
                "server_version": "0.1.0",
                "api_version": "v1",
                "allow_public_registration": True,
            }
        )

    assert error.value.errors()[0]["loc"] == ("registration_enabled",)


def test_public_response_does_not_expose_administrative_metadata() -> None:
    assert set(PublicInstanceInfoResponse.model_fields) == {
        "instance_name",
        "instance_description",
        "registration_enabled",
        "server_version",
        "api_version",
    }
