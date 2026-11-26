"""Per-user overrides for configurable country continent assignments."""

from uuid import UUID

from sqlalchemy import ForeignKey, String, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class UserContinentOverride(Base):
    """A user-specific continent assignment differing from the catalog."""

    __tablename__ = "user_continent_overrides"

    user_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    )

    country_code: Mapped[str] = mapped_column(
        String(2),
        ForeignKey("countries.code", ondelete="RESTRICT"),
        primary_key=True,
    )

    continent: Mapped[str] = mapped_column(
        String(20),
        nullable=False,
    )
