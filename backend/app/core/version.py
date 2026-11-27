
"""Application version resolved from installed package metadata."""

from importlib.metadata import PackageNotFoundError, version


def get_application_version() -> str:
    """Return the installed BeenAround backend version."""

    try:
        return version("beenaround-backend")
    except PackageNotFoundError:
        return "unknown"