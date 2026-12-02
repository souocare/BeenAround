"""Application and API version metadata."""

from importlib.metadata import PackageNotFoundError, version

API_VERSION = "v1"
API_PREFIX = f"/api/{API_VERSION}"


def get_application_version() -> str:
    """Return the installed BeenAround backend version."""

    try:
        return version("beenaround-backend")
    except PackageNotFoundError:
        return "unknown"
