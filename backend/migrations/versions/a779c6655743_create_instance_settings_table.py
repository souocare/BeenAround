"""Create instance settings table.

Revision ID: a779c6655743
Revises: b708dc362b9d
Create Date: 2026-11-28 18:00:05.028366
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


# Revision identifiers.
revision: str = "a779c6655743"
down_revision: str | Sequence[str] | None = "b708dc362b9d"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Create and initialize persistent instance-wide configuration."""

    instance_settings_table = op.create_table(
        "instance_settings",
        sa.Column(
            "id",
            sa.Integer(),
            server_default="1",
            autoincrement=False,
            nullable=False,
        ),
        sa.Column(
            "instance_name",
            sa.String(length=100),
            server_default="BeenAround",
            nullable=False,
        ),
        sa.Column(
            "instance_description",
            sa.String(length=500),
            nullable=True,
        ),
        sa.Column(
            "allow_public_registration",
            sa.Boolean(),
            server_default="0",
            nullable=False,
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "id = 1",
            name="ck_instance_settings_singleton",
        ),
        sa.CheckConstraint(
            "length(trim(instance_name)) BETWEEN 1 AND 100",
            name="ck_instance_settings_name_length",
        ),
        sa.CheckConstraint(
            "instance_description IS NULL "
            "OR length(instance_description) <= 500",
            name="ck_instance_settings_description_length",
        ),
        sa.CheckConstraint(
            "allow_public_registration IN (0, 1)",
            name="ck_instance_settings_registration_policy",
        ),
        sa.PrimaryKeyConstraint("id"),
    )

    # Every installation starts with a single configuration record.
    # Public registration must remain disabled until explicitly enabled
    # by an authorized administrator.
    op.bulk_insert(
        instance_settings_table,
        [
            {
                "id": 1,
                "instance_name": "BeenAround",
                "instance_description": None,
                "allow_public_registration": False,
            },
        ],
    )


def downgrade() -> None:
    """Remove persistent instance-wide configuration."""

    op.drop_table("instance_settings")