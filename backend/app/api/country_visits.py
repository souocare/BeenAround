"""Country visit REST endpoints."""

from uuid import UUID

from fastapi import APIRouter, HTTPException, status

from app.api.dependencies import CurrentApiUser, DatabaseSession
from app.domain.city_country_visit_association import (
    VisitDateRange,
    validate_city_country_association,
)
from app.domain.visit_dates import (
    DatePrecision,
    resolve_partial_visit_update,
)
from app.repositories.city_visits import CityVisitRepository
from app.repositories.countries import CountryRepository
from app.repositories.country_visits import CountryVisitRepository
from app.schemas.country_visits import (
    CountryVisitCreate,
    CountryVisitListResponse,
    CountryVisitResponse,
    CountryVisitUpdate,
)
from app.api.trips import get_write_engine

from app.services.country_visit_writes import (
    CountryDestinationNotFound,
    CountryVisitNotFound,
    InvalidCountryVisitUpdate,
    update_country_visit_record,
)

router = APIRouter(
    prefix="/country-visits",
    tags=["Country Visits"],
)


@router.get(
    "",
    response_model=CountryVisitListResponse,
)
def list_country_visits(
    user: CurrentApiUser,
    session: DatabaseSession,
) -> CountryVisitListResponse:
    """Return country visits belonging to the authenticated user."""

    repository = CountryVisitRepository(session)

    visits = repository.list_for_user(user.id)

    return CountryVisitListResponse(
        items=[CountryVisitResponse.model_validate(visit) for visit in visits],
        total=len(visits),
    )


@router.post(
    "",
    response_model=CountryVisitResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_country_visit(
    payload: CountryVisitCreate,
    user: CurrentApiUser,
    session: DatabaseSession,
) -> CountryVisitResponse:
    """Register a country visit for the authenticated user."""

    country_repository = CountryRepository(session)

    country = country_repository.get_by_code(payload.country_code)

    if country is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Country not found.",
        )

    visit_repository = CountryVisitRepository(session)

    visit = visit_repository.create(
        user_id=user.id,
        country_code=country.code,
        started_on=payload.started_on,
        started_on_precision=payload.started_on_precision,
        ended_on=payload.ended_on,
        ended_on_precision=payload.ended_on_precision,
    )

    return CountryVisitResponse.model_validate(visit)


@router.patch(
    "/{visit_id}",
    response_model=CountryVisitResponse,
)
def update_country_visit(
    visit_id: UUID,
    payload: CountryVisitUpdate,
    user: CurrentApiUser,
    session: DatabaseSession,
) -> CountryVisitResponse:
    """Update an owned country visit atomically."""

    try:
        visit = update_country_visit_record(
            engine=get_write_engine(session),
            user_id=user.id,
            visit_id=visit_id,
            payload=payload,
        )

    except CountryVisitNotFound as error:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(error),
        ) from error

    except CountryDestinationNotFound as error:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(error),
        ) from error

    except InvalidCountryVisitUpdate as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=str(error),
        ) from error

    return CountryVisitResponse.model_validate(visit)


@router.delete(
    "/{visit_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def delete_country_visit(
    visit_id: UUID,
    user: CurrentApiUser,
    session: DatabaseSession,
) -> None:
    """Delete a visit owned by the authenticated user."""

    repository = CountryVisitRepository(session)

    deleted = repository.delete_for_user(
        visit_id=visit_id,
        user_id=user.id,
    )

    if not deleted:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Country visit not found.",
        )
