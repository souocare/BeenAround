"""Public instance information endpoints."""

from fastapi import APIRouter, HTTPException, Response, status

from app.api.dependencies import DatabaseSession
from app.schemas.instance_settings import PublicInstanceInfoResponse
from app.services.instance_settings import (
    InstanceSettingsUnavailableError,
    get_public_info,
)

router = APIRouter(
    prefix="/instance",
    tags=["Instance"],
)


@router.get(
    "",
    response_model=PublicInstanceInfoResponse,
    responses={
        503: {
            "description": "Instance information unavailable.",
        },
    },
)
def get_instance_info(
    session: DatabaseSession,
    response: Response,
) -> PublicInstanceInfoResponse:
    """Return public information about the BeenAround installation."""

    response.headers["Cache-Control"] = "no-store"

    try:
        return get_public_info(
            session=session,
        )

    except InstanceSettingsUnavailableError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Instance information is temporarily unavailable.",
            headers={"Cache-Control": "no-store"},
        ) from error