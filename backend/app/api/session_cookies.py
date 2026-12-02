"""HTTP cookie operations for Web authentication sessions."""

from fastapi import Response

from app.core.auth_constants import WEB_SESSION_COOKIE
from app.core.config import Settings


def clear_web_session_cookie(
    *,
    response: Response,
    settings: Settings,
) -> None:
    """Remove the Web authentication cookie."""

    response.delete_cookie(
        key=WEB_SESSION_COOKIE,
        path="/api/v1",
        secure=settings.environment != "development",
        httponly=True,
        samesite="lax",
    )
