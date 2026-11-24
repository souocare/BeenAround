def normalize_username(value: object) -> object:
    """Normalize usernames before field validation."""
    if isinstance(value, str):
        return value.strip().lower()

    return value


def normalize_email(value: str | None) -> str | None:
    """Normalize an optional email address."""
    if value is None:
        return None

    normalized = value.strip().lower()

    if not normalized:
        return None

    if "@" not in normalized:
        raise ValueError("Invalid email address.")

    local, domain = normalized.rsplit("@", 1)

    if not local or not domain or "." not in domain:
        raise ValueError("Invalid email address.")

    return normalized


def normalize_display_name(value: str | None) -> str | None:
    """Normalize an optional display name."""
    if value is None:
        return None

    normalized = value.strip()

    return normalized or None
