"""Authenticated read-only travel statistics endpoints."""

from fastapi import APIRouter

from app.api.dependencies import CurrentApiUser, DatabaseSession
from app.schemas.statistics import GeographicCoverageResponse
from app.services.statistics import get_geographic_coverage
from app.schemas.statistics import StatisticsOverviewResponse
from app.services.statistics import get_statistics_overview
from app.schemas.statistics import StatisticsTimelineResponse
from app.services.statistics import get_statistics_timeline
from app.schemas.statistics_highlights import (
    StatisticsHighlightsResponse,
)
from app.services.statistics_highlights import (
    get_statistics_highlights,
)
from app.schemas.statistics_geography_rankings import (
    GeographyRankingsResponse,
)
from app.services.statistics_geography_rankings import (
    get_geography_rankings,
)
from app.schemas.statistics_geography_milestones import (
    GeographyMilestonesResponse,
)
from app.services.statistics_geography_milestones import (
    get_geography_milestones,
)
from app.schemas.statistics_geography_personal_details import (
    GeographyPersonalDetailsResponse,
)
from app.services.statistics_geography_personal_details import (
    get_geography_personal_details,
)
from app.schemas.statistics_aviation_overview import (
    AviationOverviewResponse,
)
from app.services.statistics_aviation_overview import (
    get_aviation_overview,
)
from app.schemas.statistics_aviation_rankings import (
    AviationRankingsResponse,
)
from app.services.statistics_aviation_rankings import (
    get_aviation_rankings,
)
from app.schemas.statistics_aviation_records import (
    AviationFlightRecordsResponse,
)
from app.services.statistics_aviation_flight_records import (
    get_aviation_flight_records,
)

from app.schemas.statistics_aviation_activity import (
    AviationActivityResponse,
)

from app.services.statistics_aviation_activity import (
    get_aviation_activity,
)
from app.schemas.statistics_trip_overview import (
    TripStatisticsOverviewResponse,
)

from app.services.statistics_trip_overview import (
    get_trip_statistics_overview,
)
from app.schemas.statistics_trip_records import (
    TripRecordsResponse,
)

from app.services.statistics_trip_records import (
    get_trip_records,
)
from app.schemas.statistics_trip_insights import (
    TripInsightsResponse,
)

from app.services.statistics_trip_insights import (
    get_trip_insights,
)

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


@router.get(
    "/timeline",
    response_model=StatisticsTimelineResponse,
)
def get_my_statistics_timeline(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> StatisticsTimelineResponse:
    """Return annual travel activity for the authenticated user."""

    return get_statistics_timeline(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/highlights",
    response_model=StatisticsHighlightsResponse,
)
def get_my_statistics_highlights(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> StatisticsHighlightsResponse:
    """Return personal travel highlights for the authenticated user."""

    return get_statistics_highlights(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/geography/rankings",
    response_model=GeographyRankingsResponse,
)
def get_my_geography_rankings(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> GeographyRankingsResponse:
    """Return geographic visit rankings for the authenticated user."""

    return get_geography_rankings(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/geography/milestones",
    response_model=GeographyMilestonesResponse,
)
def get_my_geography_milestones(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> GeographyMilestonesResponse:
    """Return geographic milestones for the authenticated user."""

    return get_geography_milestones(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/geography/personal-details",
    response_model=GeographyPersonalDetailsResponse,
)
def get_my_geography_personal_details(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> GeographyPersonalDetailsResponse:
    """Return residences and global wishlist statistics for the user."""

    return get_geography_personal_details(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/aviation/overview",
    response_model=AviationOverviewResponse,
)
def get_my_aviation_overview(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> AviationOverviewResponse:
    """Return additional aviation statistics for the authenticated user."""

    return get_aviation_overview(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/aviation/rankings",
    response_model=AviationRankingsResponse,
)
def get_my_aviation_rankings(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> AviationRankingsResponse:
    """Return airport, airline and route rankings for the user."""

    return get_aviation_rankings(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/aviation/records",
    response_model=AviationFlightRecordsResponse,
)
def get_my_aviation_flight_records(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> AviationFlightRecordsResponse:
    """Return distance and duration records for completed flights."""

    return get_aviation_flight_records(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/aviation/activity",
    response_model=AviationActivityResponse,
)
def get_my_aviation_activity(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> AviationActivityResponse:
    """Return annual completed-flight activity for the user."""

    return get_aviation_activity(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/trips/overview",
    response_model=TripStatisticsOverviewResponse,
)
def get_my_trip_statistics_overview(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> TripStatisticsOverviewResponse:
    """Return organization statistics for the user's Trips."""

    return get_trip_statistics_overview(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/trips/records",
    response_model=TripRecordsResponse,
)
def get_my_trip_records(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> TripRecordsResponse:
    """Return personal records for the user's organized Trips."""

    return get_trip_records(
        session=session,
        user_id=user.id,
    )


@router.get(
    "/trips/insights",
    response_model=TripInsightsResponse,
)
def get_my_trip_insights(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> TripInsightsResponse:
    """Return personal Trip organization insights."""

    return get_trip_insights(
        session=session,
        user_id=user.id,
    )
