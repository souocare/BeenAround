from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session

from app.api.dependencies import (
    CurrentApiAuthentication,
    CurrentAuthentication,
    CurrentMobileUser,
    CurrentUser,
)
from app.api.registration_route import RegistrationRoute
from app.api.session_cookies import clear_web_session_cookie
from app.core.access_tokens import AccessTokenService
from app.core.auth_constants import WEB_SESSION_COOKIE
from app.core.config import Settings, get_settings
from app.core.version import API_PREFIX
from app.db.session import get_db
from app.models.auth_session import AuthSessionType
from app.repositories.auth_sessions import AuthSessionRepository
from app.schemas.auth import (
    AuthenticatedUserResponse,
    AuthSessionResponse,
    AuthSessionsResponse,
    LoginRequest,
    LoginResponse,
    MobileLoginResponse,
    MobileLogoutRequest,
    MobileRefreshRequest,
    MobileRefreshResponse,
)
from app.schemas.registration import (
    RegistrationRequest,
    RegistrationResponse,
)
from app.services.auth_sessions import (
    AuthSessionService,
    CurrentSessionRevocationError,
    InvalidRefreshTokenError,
    InvalidSessionManagementError,
)
from app.services.authentication import (
    AuthenticationService,
    InvalidCredentialsError,
)
from app.services.registration import (
    RegistrationIdentityConflictError,
    RegistrationServiceUnavailableError,
    RegistrationUnavailableError,
    register_user,
)

router = APIRouter(prefix="/auth", tags=["Authentication"])
registration_router = APIRouter(
    route_class=RegistrationRoute,
)

DatabaseSession = Annotated[Session, Depends(get_db)]
ApplicationSettings = Annotated[Settings, Depends(get_settings)]


@registration_router.post(
    "/register",
    response_model=RegistrationResponse,
    status_code=status.HTTP_201_CREATED,
    responses={
        403: {
            "description": "Public registration is not available.",
        },
        409: {
            "description": "Username or email already exists.",
        },
        503: {
            "description": "Public registration is temporarily unavailable.",
        },
    },
)
def register(
    data: RegistrationRequest,
    response: Response,
    session: DatabaseSession,
) -> RegistrationResponse:
    """Create an account through public registration.

    Registration creates an active, non-administrator account
    without establishing an authentication session.
    """

    response.headers["Cache-Control"] = "no-store"

    try:
        return register_user(
            session=session,
            data=data,
        )

    except RegistrationUnavailableError as error:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Public registration is not available.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except RegistrationIdentityConflictError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Username or email already exists.",
            headers={"Cache-Control": "no-store"},
        ) from error

    except RegistrationServiceUnavailableError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Public registration is temporarily unavailable.",
            headers={"Cache-Control": "no-store"},
        ) from error


router.include_router(registration_router)


@router.post("/login", response_model=LoginResponse)
def login(
    data: LoginRequest,
    response: Response,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> LoginResponse:
    authentication_service = AuthenticationService(session)

    try:
        user = authentication_service.authenticate(
            login=data.login,
            password=data.password,
        )
    except InvalidCredentialsError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials.",
        ) from error

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    created_session = session_service.create(
        user_id=user.id,
        session_type=AuthSessionType.WEB,
    )

    response.set_cookie(
        key=WEB_SESSION_COOKIE,
        value=created_session.credential,
        max_age=settings.session_idle_expire_days * 24 * 60 * 60,
        httponly=True,
        secure=settings.environment != "development",
        samesite="lax",
        path=API_PREFIX,
    )

    response.headers["Cache-Control"] = "no-store"

    return LoginResponse(
        user=AuthenticatedUserResponse.model_validate(user),
    )


@router.get("/me", response_model=AuthenticatedUserResponse)
def get_me(user: CurrentUser) -> AuthenticatedUserResponse:
    """Return the currently authenticated user."""

    return AuthenticatedUserResponse.model_validate(user)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(
    response: Response,
    authentication: CurrentAuthentication,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> None:
    """Revoke the current Web session and clear its cookie."""

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    session_service.revoke_for_user(
        session_id=authentication.auth_session.id,
        user_id=authentication.user.id,
    )

    clear_web_session_cookie(
        response=response,
        settings=settings,
    )

    response.headers["Cache-Control"] = "no-store"


@router.post(
    "/mobile/login",
    response_model=MobileLoginResponse,
)
def mobile_login(
    data: LoginRequest,
    response: Response,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> MobileLoginResponse:
    """Authenticate a mobile client and issue session-bound tokens."""

    if not settings.secret_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Mobile authentication is not configured.",
        )

    token_service = AccessTokenService(
        secret_key=settings.secret_key,
        expire_minutes=settings.access_token_expire_minutes,
    )

    authentication_service = AuthenticationService(session)

    try:
        user = authentication_service.authenticate(
            login=data.login,
            password=data.password,
        )
    except InvalidCredentialsError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials.",
        ) from error

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    created_session = session_service.create(
        user_id=user.id,
        session_type=AuthSessionType.MOBILE,
    )

    access_token = token_service.create(
        user_id=user.id,
        session_id=created_session.session.id,
    )

    response.headers["Cache-Control"] = "no-store"

    return MobileLoginResponse(
        access_token=access_token,
        refresh_token=created_session.credential,
        expires_in=int(token_service.expiration.total_seconds()),
        user=AuthenticatedUserResponse.model_validate(user),
    )


@router.get(
    "/mobile/me",
    response_model=AuthenticatedUserResponse,
)
def get_mobile_me(
    user: CurrentMobileUser,
) -> AuthenticatedUserResponse:
    """Return the currently authenticated Mobile user."""

    return AuthenticatedUserResponse.model_validate(user)


@router.post(
    "/mobile/refresh",
    response_model=MobileRefreshResponse,
)
def mobile_refresh(
    data: MobileRefreshRequest,
    response: Response,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> MobileRefreshResponse:
    """Rotate a Mobile refresh credential and issue a new access token."""

    if not settings.secret_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Mobile authentication is not configured.",
        )

    token_service = AccessTokenService(
        secret_key=settings.secret_key,
        expire_minutes=settings.access_token_expire_minutes,
    )

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    try:
        rotated = session_service.rotate_mobile_credential(
            data.refresh_token,
        )
    except InvalidRefreshTokenError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid refresh token.",
            headers={"WWW-Authenticate": "Bearer"},
        ) from error

    access_token = token_service.create(
        user_id=rotated.session.user_id,
        session_id=rotated.session.id,
    )

    response.headers["Cache-Control"] = "no-store"

    return MobileRefreshResponse(
        access_token=access_token,
        refresh_token=rotated.credential,
        expires_in=int(token_service.expiration.total_seconds()),
    )


@router.post(
    "/mobile/logout",
    status_code=status.HTTP_204_NO_CONTENT,
)
def mobile_logout(
    data: MobileLogoutRequest,
    response: Response,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> None:
    """Revoke the Mobile session associated with the current refresh token."""

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    session_service.revoke_mobile_credential(
        data.refresh_token,
    )

    response.headers["Cache-Control"] = "no-store"


@router.get(
    "/sessions",
    response_model=AuthSessionsResponse,
)
def list_active_sessions(
    response: Response,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> AuthSessionsResponse:
    """List active sessions belonging to the authenticated user."""

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    sessions = service.list_active_sessions(
        user_id=authentication.user.id,
        current_session_id=authentication.auth_session.id,
    )

    response.headers["Cache-Control"] = "no-store"

    return AuthSessionsResponse(
        sessions=[
            AuthSessionResponse(
                id=item.id,
                session_type=item.session_type.value,
                created_at=item.created_at,
                last_used_at=item.last_used_at,
                expires_at=item.expires_at,
                is_current=item.id == authentication.auth_session.id,
            )
            for item in sessions
        ]
    )


@router.delete(
    "/sessions/others",
    status_code=status.HTTP_204_NO_CONTENT,
)
def revoke_all_other_sessions(
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> None:
    """Revoke all other sessions belonging to the current user."""

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    try:
        service.revoke_all_other_sessions(
            user_id=authentication.user.id,
            current_session_id=authentication.auth_session.id,
        )

    except InvalidSessionManagementError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from error


@router.delete(
    "/sessions/{session_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def revoke_session(
    session_id: UUID,
    authentication: CurrentApiAuthentication,
    session: DatabaseSession,
    settings: ApplicationSettings,
) -> None:
    """Revoke one other active session owned by the authenticated user."""

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=settings.session_idle_expire_days,
    )

    try:
        revoked = service.revoke_other_session(
            user_id=authentication.user.id,
            current_session_id=authentication.auth_session.id,
            target_session_id=session_id,
        )
    except CurrentSessionRevocationError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Use Sign Out to end the current session.",
        ) from error

    except InvalidSessionManagementError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        ) from error

    if not revoked:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Session not found.",
        )
