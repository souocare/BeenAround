"""Authenticated personal account endpoints."""

from fastapi import APIRouter, HTTPException, Response, status
from sqlalchemy.orm import Session
from app.api.dependencies import CurrentApiUser, DatabaseSession, CurrentApiAuthentication
from app.schemas.account import AccountResponse, AccountUpdateRequest, PasswordChangeRequest
from app.services.account import AccountConflictError, update_account
from app.services.password_change import (
    InvalidCurrentPasswordError,
    InvalidPasswordChangeSessionError,
    PasswordReuseError,
    change_password,
)
from app.repositories.user_preferences import UserPreferencesRepository
from app.schemas.preferences import (
    UserPreferencesResponse,
    UserPreferencesUpdateRequest,
)
from app.services.user_preferences import UserPreferencesService
from app.repositories.user_continent_overrides import (
    UserContinentOverrideRepository,
)
from app.schemas.continent_assignments import (
    ContinentAssignmentResponse,
    ContinentAssignmentsResponse,
    ContinentAssignmentUpdateRequest,
)
from app.services.continent_assignment_policy import (
    ContinentAssignmentError,
    get_allowed_continents,
)
from app.services.user_continent_assignments import (
    UserContinentAssignmentsService,
)
from sqlalchemy import Engine
from sqlalchemy.exc import OperationalError

from app.repositories.personal_export import PersonalExportIntegrityError
from app.schemas.personal_export import PersonalExport
from app.services.personal_export import PersonalExportService
from app.api.personal_import import router as personal_import_router

router = APIRouter(
    prefix="/account",
    tags=["Account"],
)


def _continent_assignments_service(
    session: Session,
) -> UserContinentAssignmentsService:
    """Build the continent assignments service for a database session."""

    return UserContinentAssignmentsService(
        session=session,
        repository=UserContinentOverrideRepository(session),
    )


@router.get(
    "/me",
    response_model=AccountResponse,
)
def get_my_account(
    user: CurrentApiUser,
    response: Response,
) -> AccountResponse:
    """Return the authenticated user's personal account information."""

    response.headers["Cache-Control"] = "no-store"

    return AccountResponse.model_validate(user)


@router.patch(
    "/me",
    response_model=AccountResponse,
)
def update_my_account(
    data: AccountUpdateRequest,
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> AccountResponse:
    """Update editable fields of the authenticated user's account."""

    response.headers["Cache-Control"] = "no-store"

    try:
        updated_user = update_account(
            session=session,
            user=user,
            data=data,
        )
    except AccountConflictError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=str(error),
        ) from error

    return AccountResponse.model_validate(updated_user)


@router.post(
    "/me/change-password",
    status_code=status.HTTP_204_NO_CONTENT,
)
def change_my_password(
    data: PasswordChangeRequest,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
) -> Response:
    """Change the current user's password and revoke other sessions."""

    try:
        change_password(
            session=session,
            user=authentication.user,
            auth_session=authentication.auth_session,
            data=data,
        )

    except InvalidCurrentPasswordError as error:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Current password is incorrect.",
        ) from error

    except PasswordReuseError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="New password must differ from the current password.",
        ) from error

    except InvalidPasswordChangeSessionError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from error

    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"},
    )


@router.get(
    "/preferences",
    response_model=UserPreferencesResponse,
)
def get_my_preferences(
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> UserPreferencesResponse:
    """Return the authenticated user's effective preferences."""

    service = UserPreferencesService(
        session=session,
        repository=UserPreferencesRepository(session),
    )

    preferences = service.get_preferences(
        user_id=user.id,
    )

    response.headers["Cache-Control"] = "no-store"

    return UserPreferencesResponse.model_validate(preferences)


@router.patch(
    "/preferences",
    response_model=UserPreferencesResponse,
)
def update_my_preferences(
    data: UserPreferencesUpdateRequest,
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> UserPreferencesResponse:
    """Update the authenticated user's preferences."""

    service = UserPreferencesService(
        session=session,
        repository=UserPreferencesRepository(session),
    )

    preferences = service.update_preferences(
        user_id=user.id,
        changes=data.changes(),
    )

    response.headers["Cache-Control"] = "no-store"

    return UserPreferencesResponse.model_validate(preferences)


@router.get(
    "/continent-assignments",
    response_model=ContinentAssignmentsResponse,
)
def get_my_continent_assignments(
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> ContinentAssignmentsResponse:
    """Return configurable countries and the user's effective assignments."""

    service = _continent_assignments_service(session)

    assignments = service.list_assignments(
        user_id=user.id,
    )

    response.headers["Cache-Control"] = "no-store"

    return ContinentAssignmentsResponse(
        items=[
            ContinentAssignmentResponse.model_validate(assignment) for assignment in assignments
        ],
    )


@router.put(
    "/continent-assignments/{country_code}",
    response_model=ContinentAssignmentResponse,
)
def update_my_continent_assignment(
    country_code: str,
    data: ContinentAssignmentUpdateRequest,
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> ContinentAssignmentResponse:
    """Set the authenticated user's continent assignment for a country."""

    if not get_allowed_continents(country_code):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Configurable country not found.",
        )

    service = _continent_assignments_service(session)

    try:
        assignment = service.set_assignment(
            user_id=user.id,
            country_code=country_code,
            continent=data.continent,
        )

    except ContinentAssignmentError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=str(error),
        ) from error

    response.headers["Cache-Control"] = "no-store"

    return ContinentAssignmentResponse.model_validate(assignment)


@router.delete(
    "/continent-assignments/{country_code}",
    response_model=ContinentAssignmentResponse,
)
def reset_my_continent_assignment(
    country_code: str,
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> ContinentAssignmentResponse:
    """Restore the default continent for a configurable country."""

    if not get_allowed_continents(country_code):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Configurable country not found.",
        )

    service = _continent_assignments_service(session)

    assignment = service.reset_assignment(
        user_id=user.id,
        country_code=country_code,
    )

    response.headers["Cache-Control"] = "no-store"

    return ContinentAssignmentResponse.model_validate(assignment)


@router.get(
    "/export",
    response_model=PersonalExport,
    responses={
        401: {
            "description": "Authentication required.",
        },
        500: {
            "description": "Personal export could not be generated.",
        },
        503: {
            "description": "Personal export temporarily unavailable.",
        },
    },
)
def export_my_data(
    user: CurrentApiUser,
    session: DatabaseSession,
    response: Response,
) -> PersonalExport:
    """Download a versioned export of the authenticated user's travel data."""

    user_id = user.id
    engine = session.get_bind()

    if not isinstance(engine, Engine):
        raise RuntimeError("Personal export requires an engine-bound database session.")

    service = PersonalExportService(
        engine=engine,
    )

    try:
        document = service.export(
            user_id=user_id,
        )

    except PersonalExportIntegrityError as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Personal export could not be generated.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except OperationalError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Personal export temporarily unavailable.",
            headers={"Cache-Control": "no-store"},
        ) from error

    filename = f"beenaround-export-{document.exported_at.date().isoformat()}.json"

    response.headers["Cache-Control"] = "no-store"
    response.headers["Content-Disposition"] = f'attachment; filename="{filename}"'
    response.headers["X-Content-Type-Options"] = "nosniff"

    return document


router.include_router(personal_import_router)
