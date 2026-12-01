"""Authenticated native personal data import endpoints."""

import re
from collections.abc import Callable
from typing import TypeVar

from app.schemas.personal_export import PersonalExport
from fastapi import (
    APIRouter,
    Header,
    HTTPException,
    Request,
    Response,
    status,
)
from sqlalchemy import Engine
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool

from app.api.dependencies import CurrentApiUser, DatabaseSession
from app.api.personal_import_responses import (
    build_import_preview_response,
    build_import_summary,
)
from app.repositories.personal_export import PersonalExportIntegrityError
from app.repositories.personal_import import PersonalImportIntegrityError
from app.schemas.personal_import import (
    MAX_IMPORT_BYTES,
    PersonalImportDocumentError,
)
from app.schemas.personal_import_result import (
    PersonalImportPreviewResponse,
    PersonalImportResponse,
)
from app.services.personal_import import (
    PersonalImportBlockedError,
    PersonalImportService,
    PersonalImportStalePreviewError,
)


router = APIRouter()

_PREVIEW_TOKEN_PATTERN = re.compile(r"[0-9a-f]{64}")

_NO_STORE_HEADERS = {
    "Cache-Control": "no-store",
}
_IMPORT_REQUEST_BODY = {
    "requestBody": {
        "required": True,
        "description": (
            "A native BeenAround personal export document, "
            "as returned by GET /account/export. "
            "The original JSON content must be submitted unchanged "
            "when confirming an import."
        ),
        "content": {
            "application/json": {
                "schema": {
                    "type": "object",
                    "required": [
                        "format",
                        "schema_version",
                        "exported_at",
                        "reference_data",
                        "data",
                    ],
                    "properties": {
                        "format": {
                            "type": "string",
                            "const": "beenaround.personal-export",
                        },
                        "schema_version": {
                            "type": "integer",
                            "const": 1,
                        },
                        "exported_at": {
                            "type": "string",
                            "format": "date-time",
                        },
                        "reference_data": {
                            "type": "object",
                        },
                        "data": {
                            "type": "object",
                        },
                    },
                },
            },
        },
    },
}

ResultType = TypeVar("ResultType")


def _import_service(
    session: Session,
) -> PersonalImportService:
    """Build the import service using the configured database engine."""

    engine = session.get_bind()

    if not isinstance(engine, Engine):
        raise RuntimeError("Personal import requires an engine-bound database session.")

    return PersonalImportService(engine=engine)


async def _read_import_content(
    request: Request,
) -> bytes:
    """Read a bounded JSON request without buffering an unlimited body."""

    content_type = request.headers.get("content-type", "").split(";", 1)[0].strip().lower()

    if content_type != "application/json":
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="A JSON import document is required.",
            headers=_NO_STORE_HEADERS,
        )

    content_encoding = request.headers.get("content-encoding", "identity").strip().lower()

    if content_encoding != "identity":
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Compressed import requests are not supported.",
            headers=_NO_STORE_HEADERS,
        )

    content_length = request.headers.get("content-length")

    if content_length is not None:
        try:
            length = int(content_length)
        except ValueError:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid request content length.",
                headers=_NO_STORE_HEADERS,
            ) from None

        if length < 0:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid request content length.",
                headers=_NO_STORE_HEADERS,
            )

        if length > MAX_IMPORT_BYTES:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail="The import document is too large.",
                headers=_NO_STORE_HEADERS,
            )

    content = bytearray()

    async for chunk in request.stream():
        if len(content) + len(chunk) > MAX_IMPORT_BYTES:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail="The import document is too large.",
                headers=_NO_STORE_HEADERS,
            )

        content.extend(chunk)

    return bytes(content)


async def _run_import_operation(
    operation: Callable[..., ResultType],
    **kwargs,
) -> ResultType:
    """Run synchronous import work outside the event loop."""

    try:
        return await run_in_threadpool(
            operation,
            **kwargs,
        )

    except PersonalImportDocumentError as error:
        raise HTTPException(
            status_code=422,
            detail=str(error),
            headers=_NO_STORE_HEADERS,
        ) from error

    except PersonalImportBlockedError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "code": "import_blocked",
                "message": "The import contains blocking issues.",
            },
            headers=_NO_STORE_HEADERS,
        ) from error

    except PersonalImportStalePreviewError as error:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "code": "stale_preview",
                "message": "The import preview is no longer current.",
            },
            headers=_NO_STORE_HEADERS,
        ) from error

    except (
        PersonalExportIntegrityError,
        PersonalImportIntegrityError,
        IntegrityError,
    ) as error:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Personal import could not be completed.",
            headers=_NO_STORE_HEADERS,
        ) from error

    except OperationalError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Personal import temporarily unavailable.",
            headers=_NO_STORE_HEADERS,
        ) from error


@router.post(
    "/import/preview",
    response_model=PersonalImportPreviewResponse,
    openapi_extra=_IMPORT_REQUEST_BODY,
    responses={
        401: {"description": "Authentication required."},
        413: {"description": "Import document too large."},
        415: {"description": "Unsupported content type or encoding."},
        422: {"description": "Invalid import document."},
        500: {"description": "Import preview could not be generated."},
        503: {"description": "Personal import temporarily unavailable."},
    },
)
async def preview_my_import(
    request: Request,
    response: Response,
    user: CurrentApiUser,
    session: DatabaseSession,
    include_preferences: bool = False,
) -> PersonalImportPreviewResponse:
    """Preview a native personal import without modifying user data."""

    user_id = user.id
    service = _import_service(session)

    content = await _read_import_content(request)

    preview = await _run_import_operation(
        service.preview,
        user_id=user_id,
        content=content,
        include_preferences=include_preferences,
    )

    response.headers["Cache-Control"] = "no-store"

    return build_import_preview_response(
        preview,
        include_preferences=include_preferences,
    )


@router.post(
    "/import",
    response_model=PersonalImportResponse,
    openapi_extra=_IMPORT_REQUEST_BODY,
    responses={
        400: {"description": "Invalid preview token."},
        401: {"description": "Authentication required."},
        409: {"description": "Import blocked or preview outdated."},
        413: {"description": "Import document too large."},
        415: {"description": "Unsupported content type or encoding."},
        422: {"description": "Invalid import document."},
        500: {"description": "Personal import could not be completed."},
        503: {"description": "Personal import temporarily unavailable."},
    },
)
async def import_my_data(
    request: Request,
    response: Response,
    user: CurrentApiUser,
    session: DatabaseSession,
    include_preferences: bool = False,
    preview_token: str | None = Header(
        default=None,
        alias="X-Import-Preview-Token",
    ),
) -> PersonalImportResponse:
    """Execute a confirmed native import in one atomic transaction."""

    if preview_token is None or _PREVIEW_TOKEN_PATTERN.fullmatch(preview_token) is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="A valid import preview token is required.",
            headers=_NO_STORE_HEADERS,
        )

    user_id = user.id
    service = _import_service(session)

    content = await _read_import_content(request)

    plan = await _run_import_operation(
        service.execute,
        user_id=user_id,
        content=content,
        preview_token=preview_token,
        include_preferences=include_preferences,
    )

    response.headers["Cache-Control"] = "no-store"

    return PersonalImportResponse(
        summary=build_import_summary(plan),
    )
