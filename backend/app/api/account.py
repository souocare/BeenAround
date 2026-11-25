"""Authenticated personal account endpoints."""

from fastapi import APIRouter, HTTPException, Response, status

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

router = APIRouter(
    prefix="/account",
    tags=["Account"],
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
