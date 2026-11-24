"""Authenticated personal account endpoints."""

from fastapi import APIRouter, HTTPException, Response, status

from app.api.dependencies import CurrentApiUser, DatabaseSession
from app.schemas.account import AccountResponse, AccountUpdateRequest
from app.services.account import AccountConflictError, update_account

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
