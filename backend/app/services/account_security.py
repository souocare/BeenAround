"""Shared security errors for authenticated account operations."""


class InvalidCurrentPasswordError(Exception):
    """The supplied current password is invalid or outdated."""
