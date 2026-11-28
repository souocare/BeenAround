"""Persistent instance-wide application settings."""

from sqlalchemy import Boolean, CheckConstraint, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin


class InstanceSettings(TimestampMixin, Base):
    """Global configuration belonging to a BeenAround installation.

    Exactly one configuration record is expected to exist.

    The singleton primary key and database constraint prevent multiple
    configuration records. The initial record is created by Alembic.
    """

    __tablename__ = "instance_settings"

    __table_args__ = (
        CheckConstraint(
            "id = 1",
            name="ck_instance_settings_singleton",
        ),
        CheckConstraint(
            "length(trim(instance_name)) BETWEEN 1 AND 100",
            name="ck_instance_settings_name_length",
        ),
        CheckConstraint(
            "instance_description IS NULL "
            "OR length(instance_description) <= 500",
            name="ck_instance_settings_description_length",
        ),
        CheckConstraint(
            "allow_public_registration IN (0, 1)",
            name="ck_instance_settings_registration_policy",
        ),
    )

    id: Mapped[int] = mapped_column(
        Integer,
        primary_key=True,
        autoincrement=False,
        default=1,
        server_default="1",
    )

    instance_name: Mapped[str] = mapped_column(
        String(100),
        nullable=False,
        default="BeenAround",
        server_default="BeenAround",
    )

    instance_description: Mapped[str | None] = mapped_column(
        String(500),
        nullable=True,
    )

    allow_public_registration: Mapped[bool] = mapped_column(
        Boolean,
        nullable=False,
        default=False,
        server_default="0",
    )