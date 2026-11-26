"""Administrative API endpoints."""

from fastapi import APIRouter, Depends, Response

from app.api.dependencies import DatabaseSession, require_api_admin
from app.repositories.users import count_users
from app.schemas.admin import AdminOverviewResponse


router = APIRouter(
    prefix="/admin",
    tags=["Administration"],
    dependencies=[Depends(require_api_admin)],
)


@router.get(
    "/overview",
    response_model=AdminOverviewResponse,
)
def get_admin_overview(
    session: DatabaseSession,
    response: Response,
) -> AdminOverviewResponse:
    """Return basic information about the installation."""

    response.headers["Cache-Control"] = "no-store"

    return AdminOverviewResponse(
        users_count=count_users(session),
    )