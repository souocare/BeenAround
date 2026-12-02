"""Authenticated personal account endpoints."""

from fastapi import APIRouter, HTTPException, Response, status
from sqlalchemy import Engine
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.orm import Session

from app.api.dependencies import (
    ApplicationSettings,
    CurrentApiAuthentication,
    CurrentApiUser,
    DatabaseSession,
)
from app.api.personal_import import router as personal_import_router
from app.api.sensitive_route import AccountSecurityRoute
from app.api.session_cookies import clear_web_session_cookie
from app.models.auth_session import AuthSessionType
from app.repositories.account_deletion import AccountDeletionIntegrityError
from app.repositories.personal_export import PersonalExportIntegrityError
from app.repositories.user_continent_overrides import (
    UserContinentOverrideRepository,
)
from app.repositories.user_preferences import UserPreferencesRepository
from app.schemas.account import (
    AccountDeletionRequest,
    AccountResponse,
    AccountUpdateRequest,
    PasswordChangeRequest,
)
from app.schemas.continent_assignments import (
    ContinentAssignmentResponse,
    ContinentAssignmentsResponse,
    ContinentAssignmentUpdateRequest,
)
from app.schemas.personal_export import PersonalExport
from app.schemas.preferences import (
    UserPreferencesResponse,
    UserPreferencesUpdateRequest,
)
from app.services.account import AccountConflictError, update_account
from app.services.account_deletion import (
    InvalidAccountDeletionSessionError,
    delete_account,
)
from app.services.account_security import InvalidCurrentPasswordError
from app.services.administrator_policy import LastActiveAdministratorError
from app.services.continent_assignment_policy import (
    ContinentAssignmentError,
    get_allowed_continents,
)
from app.services.password_change import (
    InvalidPasswordChangeSessionError,
    PasswordReuseError,
    change_password,
)
from app.services.personal_export import PersonalExportService
from app.services.user_continent_assignments import (
    UserContinentAssignmentsService,
)
from app.services.user_preferences import UserPreferencesService

router = APIRouter(
    prefix="/account",
    tags=["Account"],
)

account_security_router = APIRouter(
    route_class=AccountSecurityRoute,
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


@account_security_router.post(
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
            headers={"Cache-Control": "no-store"},
        ) from error

    except PasswordReuseError as error:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="New password must differ from the current password.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except InvalidPasswordChangeSessionError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
            headers={"Cache-Control": "no-store"},
        ) from error

    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"},
    )


@account_security_router.delete(
    "/me",
    status_code=status.HTTP_204_NO_CONTENT,
    responses={
        400: {
            "description": "Current password is incorrect.",
        },
        401: {
            "description": "Authentication required.",
        },
        403: {
            "description": "Request forbidden.",
        },
        409: {
            "description": "The last active administrator cannot be deleted.",
        },
        500: {
            "description": "Account deletion could not be completed.",
        },
        503: {
            "description": "Account deletion temporarily unavailable.",
        },
    },
)
def delete_my_account(
    data: AccountDeletionRequest,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> Response:
    """Permanently delete the authenticated account and its owned data."""

    is_web_session = authentication.auth_session.session_type == AuthSessionType.WEB

    try:
        delete_account(
            session=session,
            user=authentication.user,
            auth_session=authentication.auth_session,
            data=data,
        )

    except InvalidCurrentPasswordError as error:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Current password is incorrect.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except InvalidAccountDeletionSessionError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except LastActiveAdministratorError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="The last active administrator cannot be deleted.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except (IntegrityError, AccountDeletionIntegrityError) as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Account deletion could not be completed.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except OperationalError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Account deletion temporarily unavailable.",
            headers={"Cache-Control": "no-store"},
        ) from error

    response = Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"},
    )

    if is_web_session:
        clear_web_session_cookie(
            response=response,
            settings=settings,
        )

    return response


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


router.include_router(account_security_router)
router.include_router(personal_import_router)
