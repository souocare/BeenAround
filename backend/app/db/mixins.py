from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import DateTime, Uuid, func
from sqlalchemy.orm import Mapped, mapped_column


def _default_portable_id(context) -> UUID:
    """Reuse the original record identity when no portable ID is supplied."""

    record_id = context.get_current_parameters().get("id")

    if record_id is not None:
        return record_id

    return uuid4()


class TimestampMixin:
    """Creation and modification timestamps for persisted entities."""

    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
    )

    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class PortableIdentityMixin:
    """Stable identity for personal records across accounts and instances."""

    portable_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        nullable=False,
        default=_default_portable_id,
    )
