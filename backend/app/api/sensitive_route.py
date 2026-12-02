"""Safe HTTP validation errors for sensitive API requests."""

from collections.abc import Awaitable, Callable
from typing import ClassVar

from fastapi import Request, Response, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.routing import APIRoute


_VALIDATION_MESSAGES = {
    "missing": "Field is required.",
    "string_type": "Value must be a string.",
    "string_too_short": "Value is too short.",
    "string_too_long": "Value is too long.",
    "string_pattern_mismatch": "Value has an invalid format.",
    "value_error": "Invalid value.",
    "extra_forbidden": "Unexpected field.",
    "json_invalid": "Invalid JSON.",
    "model_attributes_type": "Invalid request body.",
    "model_type": "Invalid request body.",
    "dict_type": "Invalid request body.",
}

_VALIDATION_TYPE_ALIASES = {
    "too_short": "string_too_short",
    "too_long": "string_too_long",
}


class SensitiveRequestRoute(APIRoute):
    """Prevent sensitive request input from appearing in HTTP errors."""

    allowed_body_fields: ClassVar[frozenset[str]] = frozenset()

    def _sanitize_location(self, location: object) -> list[str]:
        """Return only explicitly recognized request field locations."""

        if (
            isinstance(location, (tuple, list))
            and len(location) == 2
            and location[0] == "body"
            and isinstance(location[1], str)
            and location[1] in self.allowed_body_fields
        ):
            return ["body", location[1]]

        return ["body"]

    def get_route_handler(
        self,
    ) -> Callable[[Request], Awaitable[Response]]:
        original_handler = super().get_route_handler()

        async def route_handler(request: Request) -> Response:
            try:
                return await original_handler(request)

            except RequestValidationError as error:
                details = []

                for item in error.errors():
                    error_type = item.get("type")

                    if isinstance(error_type, str):
                        error_type = _VALIDATION_TYPE_ALIASES.get(
                            error_type,
                            error_type,
                        )
                    else:
                        error_type = "value_error"

                    if error_type not in _VALIDATION_MESSAGES:
                        error_type = "value_error"

                    details.append(
                        {
                            "type": error_type,
                            "loc": self._sanitize_location(
                                item.get("loc"),
                            ),
                            "msg": _VALIDATION_MESSAGES[error_type],
                        },
                    )

                return JSONResponse(
                    status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                    content={"detail": details},
                    headers={"Cache-Control": "no-store"},
                )

        return route_handler


class AccountSecurityRoute(SensitiveRequestRoute):
    """Protect validation errors for sensitive account operations."""

    allowed_body_fields = frozenset(
        {
            "current_password",
            "new_password",
        },
    )
