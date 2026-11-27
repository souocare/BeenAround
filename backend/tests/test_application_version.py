"""Tests for application version resolution."""

from importlib.metadata import PackageNotFoundError

import pytest

from app.core import version as version_module


def test_application_version_uses_package_metadata(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    def fake_version(package_name: str) -> str:
        assert package_name == "beenaround-backend"
        return "1.2.3"

    monkeypatch.setattr(version_module, "version", fake_version)

    assert version_module.get_application_version() == "1.2.3"


def test_application_version_handles_missing_package_metadata(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    def missing_version(package_name: str) -> str:
        raise PackageNotFoundError(package_name)

    monkeypatch.setattr(version_module, "version", missing_version)

    assert version_module.get_application_version() == "unknown"


def test_application_version_preserves_unexpected_errors(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    def invalid_version(package_name: str) -> str:
        raise RuntimeError("Unexpected metadata error")

    monkeypatch.setattr(version_module, "version", invalid_version)

    with pytest.raises(RuntimeError, match="Unexpected metadata error"):
        version_module.get_application_version()
