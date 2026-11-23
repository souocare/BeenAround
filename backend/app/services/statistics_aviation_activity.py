"""Read-only annual aviation activity statistics."""

from uuid import UUID

from sqlalchemy.orm import Session

from app.schemas.statistics_aviation_activity import (
    AviationActivityResponse,
    AviationActivityYear,
)

from app.services.statistics_flight_activity import (
    get_annual_flight_activity,
)


def get_aviation_activity(
    *,
    session: Session,
    user_id: UUID,
) -> AviationActivityResponse:
    """Return completed-flight activity grouped by departure year."""

    annual_activity = get_annual_flight_activity(
        session=session,
        user_id=user_id,
    )

    return AviationActivityResponse(
        years=[
            AviationActivityYear(
                year=item.year,
                flights=item.flights,
                distance_km=round(item.distance_km, 1),
                flights_with_distance=item.flights_with_distance,
            )
            for item in annual_activity
        ]
    )
