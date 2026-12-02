"""Safe HTTP validation errors for public account registration."""

from app.api.sensitive_route import SensitiveRequestRoute


class RegistrationRoute(SensitiveRequestRoute):
    """Prevent sensitive registration input from appearing in HTTP errors."""

    allowed_body_fields = frozenset(
        {
            "username",
            "email",
            "display_name",
            "password",
        },
    )
