import pytest

from app.core.csrf import (
    is_allowed_request_origin,
    normalize_origin,
    origin_from_referer,
)


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("https://example.com", "https://example.com"),
        ("HTTPS://EXAMPLE.COM", "https://example.com"),
        ("https://example.com:443", "https://example.com"),
        ("http://localhost:3000", "http://localhost:3000"),
        ("https://example.com/path", None),
        ("https://example.com?query=1", None),
        ("https://user@example.com", None),
        ("null", None),
        ("", None),
    ],
)
def test_normalize_origin(value: str, expected: str | None) -> None:
    assert normalize_origin(value) == expected


def test_origin_from_referer() -> None:
    assert origin_from_referer("https://example.com/trips/123") == "https://example.com"


def test_allowed_origin_is_accepted() -> None:
    assert is_allowed_request_origin(
        origin="https://example.com",
        referer=None,
        allowed_origins=["https://example.com"],
    )


def test_external_origin_is_rejected() -> None:
    assert not is_allowed_request_origin(
        origin="https://evil.example",
        referer=None,
        allowed_origins=["https://example.com"],
    )


def test_missing_origin_and_referer_are_rejected() -> None:
    assert not is_allowed_request_origin(
        origin=None,
        referer=None,
        allowed_origins=["https://example.com"],
    )


def test_valid_referer_is_accepted() -> None:
    assert is_allowed_request_origin(
        origin=None,
        referer="https://example.com/trips",
        allowed_origins=["https://example.com"],
    )


def test_origin_takes_precedence_over_referer() -> None:
    assert not is_allowed_request_origin(
        origin="https://evil.example",
        referer="https://example.com/trips",
        allowed_origins=["https://example.com"],
    )


def test_no_allowed_origins_fails_closed() -> None:
    assert not is_allowed_request_origin(
        origin="https://example.com",
        referer=None,
        allowed_origins=[],
    )

@pytest.mark.parametrize(
    "origin",
    [
        "https://example.com.evil.example",
        "https://evil-example.com",
        "http://example.com",
        "https://example.com:8443",
        "https://example.com/path",
        "https://example.com?next=/",
        "https://user@example.com",
        "https://example.com@evil.example",
        "null",
        "file://example.com",
        "javascript://example.com",
        "",
    ],
)
def test_untrusted_or_ambiguous_origins_are_rejected(
    origin: str,
) -> None:
    assert not is_allowed_request_origin(
        origin=origin,
        referer=None,
        allowed_origins=["https://example.com"],
    )

@pytest.mark.parametrize(
    ("origin", "allowed"),
    [
        ("https://example.com:443", "https://example.com"),
        ("http://example.com:80", "http://example.com"),
        ("HTTPS://EXAMPLE.COM", "https://example.com"),
        ("http://localhost:3000", "http://localhost:3000"),
    ],
)
def test_equivalent_origins_are_accepted(
    origin: str,
    allowed: str,
) -> None:
    assert is_allowed_request_origin(
        origin=origin,
        referer=None,
        allowed_origins=[allowed],
    )

def test_invalid_origin_cannot_fallback_to_valid_referer() -> None:
    assert not is_allowed_request_origin(
        origin="null",
        referer="https://example.com/trips",
        allowed_origins=["https://example.com"],
    )


def test_referer_with_untrusted_hostname_is_rejected() -> None:
    assert not is_allowed_request_origin(
        origin=None,
        referer="https://example.com.evil.example/trips",
        allowed_origins=["https://example.com"],
    )


def test_referer_with_userinfo_cannot_impersonate_origin() -> None:
    assert not is_allowed_request_origin(
        origin=None,
        referer="https://example.com@evil.example/trips",
        allowed_origins=["https://example.com"],
    )