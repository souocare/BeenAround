"""Administrative API endpoints."""

from typing import Annotated

from fastapi import APIRouter, Depends, Query, Response, HTTPException, status

from app.api.dependencies import DatabaseSession, require_api_admin
from app.repositories.users import count_users, list_users
from app.schemas.admin import (
    AdminOverviewResponse,
    AdminUserResponse,
    AdminUsersListResponse,
    AdminUserCreateRequest,
    AdminUserAdminStatusRequest,
    AdminSessionRevocationResponse,
)
from app.services.user_administration import (
    AdminUserAlreadyExistsError,
    create_admin_user,
)
from uuid import UUID

from app.api.dependencies import AdminApiUser
from app.schemas.admin import AdminUserStatusRequest
from app.services.user_administration import (
    AdminSelfDeactivationError,
    AdminUserNotFoundError,
    InvalidActingAdministratorError,
    LastActiveAdministratorError,
    set_admin_user_active,
    AdminSelfDemotionError,
    set_admin_user_privileges,
)
from app.api.dependencies import CurrentApiAuthentication
from app.schemas.admin import AdminUserPasswordResetRequest
from app.services.user_administration import (
    AdminPasswordReuseError,
    AdminSelfPasswordResetError,
    InvalidActingAdministratorSessionError,
    reset_admin_user_password,
    AdminSelfSessionRevocationError,
    revoke_admin_user_sessions,
)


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


@router.get(
    "/users",
    response_model=AdminUsersListResponse,
)
def get_admin_users(
    session: DatabaseSession,
    response: Response,
    search: Annotated[
        str | None,
        Query(max_length=200),
    ] = None,
    is_active: bool | None = None,
    is_admin: bool | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> AdminUsersListResponse:
    """List accounts visible to an authenticated administrator."""

    response.headers["Cache-Control"] = "no-store"

    users, total = list_users(
        session,
        search=search,
        is_active=is_active,
        is_admin=is_admin,
        limit=limit,
        offset=offset,
    )

    return AdminUsersListResponse(
        items=[AdminUserResponse.model_validate(user) for user in users],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/users",
    response_model=AdminUserResponse,
    status_code=status.HTTP_201_CREATED,
)
def post_admin_user(
    data: AdminUserCreateRequest,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
    response: Response,
) -> AdminUserResponse:
    """Create a new user account through instance administration."""

    response.headers["Cache-Control"] = "no-store"

    try:
        user = create_admin_user(
            session=session,
            administrator_id=authentication.user.id,
            auth_session_id=authentication.auth_session.id,
            data=data,
        )

    except InvalidActingAdministratorSessionError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from exc

    except InvalidActingAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Administrator access is no longer valid.",
        ) from exc
    except AdminUserAlreadyExistsError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Username or email already exists.",
        ) from exc

    return AdminUserResponse.model_validate(user)


@router.patch(
    "/users/{user_id}/status",
    response_model=AdminUserResponse,
)
def patch_admin_user_status(
    user_id: UUID,
    data: AdminUserStatusRequest,
    session: DatabaseSession,
    response: Response,
    authentication: CurrentApiAuthentication,
) -> AdminUserResponse:
    """Activate or deactivate a user account."""

    response.headers["Cache-Control"] = "no-store"

    try:
        user = set_admin_user_active(
            session=session,
            administrator_id=authentication.user.id,
            auth_session_id=authentication.auth_session.id,
            target_user_id=user_id,
            is_active=data.is_active,
        )

    except AdminUserNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User account not found.",
        ) from exc

    except InvalidActingAdministratorSessionError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from exc

    except InvalidActingAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Administrator access is no longer valid.",
        ) from exc

    except AdminSelfDeactivationError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Administrators cannot deactivate their own account.",
        ) from exc

    except LastActiveAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="The last active administrator cannot be deactivated.",
        ) from exc

    return AdminUserResponse.model_validate(user)


@router.patch(
    "/users/{user_id}/admin-status",
    response_model=AdminUserResponse,
)
def patch_admin_user_admin_status(
    user_id: UUID,
    data: AdminUserAdminStatusRequest,
    session: DatabaseSession,
    response: Response,
    authentication: CurrentApiAuthentication,
) -> AdminUserResponse:
    """Grant or revoke administrator privileges for an account."""

    response.headers["Cache-Control"] = "no-store"

    try:
        user = set_admin_user_privileges(
            session=session,
            administrator_id=authentication.user.id,
            auth_session_id=authentication.auth_session.id,
            target_user_id=user_id,
            is_admin=data.is_admin,
        )

    except AdminUserNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User account not found.",
        ) from exc

    except InvalidActingAdministratorSessionError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from exc

    except InvalidActingAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Administrator access is no longer valid.",
        ) from exc

    except AdminSelfDemotionError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Administrators cannot remove their own privileges.",
        ) from exc

    except LastActiveAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="The last active administrator cannot be demoted.",
        ) from exc

    return AdminUserResponse.model_validate(user)


@router.post(
    "/users/{user_id}/password-reset",
    status_code=status.HTTP_204_NO_CONTENT,
)
def post_admin_user_password_reset(
    user_id: UUID,
    data: AdminUserPasswordResetRequest,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
) -> Response:
    """Reset another user's password and revoke their sessions."""

    try:
        reset_admin_user_password(
            session=session,
            administrator_id=authentication.user.id,
            auth_session_id=authentication.auth_session.id,
            target_user_id=user_id,
            data=data,
        )

    except InvalidActingAdministratorSessionError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from exc

    except InvalidActingAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Administrator access is no longer valid.",
        ) from exc

    except AdminUserNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User account not found.",
        ) from exc

    except AdminSelfPasswordResetError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Administrators must use their personal password settings.",
        ) from exc

    except AdminPasswordReuseError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="New password must differ from the current password.",
        ) from exc

    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"},
    )


@router.post(
    "/users/{user_id}/sessions/revoke",
    response_model=AdminSessionRevocationResponse,
)
def post_admin_user_sessions_revoke(
    user_id: UUID,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
    response: Response,
) -> AdminSessionRevocationResponse:
    """Revoke all authentication sessions belonging to another account."""

    response.headers["Cache-Control"] = "no-store"

    try:
        revoked_count = revoke_admin_user_sessions(
            session=session,
            administrator_id=authentication.user.id,
            auth_session_id=authentication.auth_session.id,
            target_user_id=user_id,
        )

    except InvalidActingAdministratorSessionError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from exc

    except InvalidActingAdministratorError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Administrator access is no longer valid.",
        ) from exc

    except AdminUserNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User account not found.",
        ) from exc

    except AdminSelfSessionRevocationError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Administrators must manage their own sessions through account settings.",
        ) from exc

    return AdminSessionRevocationResponse(
        revoked_count=revoked_count,
    )
