"""Authenticated read-only travel statistics endpoints."""

from fastapi import APIRouter

from app.api.dependencies import CurrentApiUser, DatabaseSession
from app.schemas.statistics import GeographicCoverageResponse
from app.services.statistics import get_geographic_coverage
from app.schemas.statistics import StatisticsOverviewResponse
from app.services.statistics import get_statistics_overview

router = APIRouter(
    prefix="/statistics",
    tags=["Statistics"],
)


@router.get(
    "/geography/coverage",
    response_model=GeographicCoverageResponse,
)
def get_my_geographic_coverage(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> GeographicCoverageResponse:
    """Return geographic exploration for the authenticated user."""

    return get_geographic_coverage(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/overview",
    response_model=StatisticsOverviewResponse,
)
def get_my_statistics_overview(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> StatisticsOverviewResponse:
    """Return the authenticated user's main travel statistics."""

    return get_statistics_overview(
        session=session,
        user_id=user.id,
    )
