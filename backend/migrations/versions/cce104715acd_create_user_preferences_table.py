"""Create user preferences table.

Revision ID: cce104715acd
Revises: 9ad5d0b8f551
Create Date: 2026-11-25 16:51:30.342970
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# Revision identifiers.
revision: str = "cce104715acd"
down_revision: str | Sequence[str] | None = "9ad5d0b8f551"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Create persistent per-user preferences."""

    op.create_table(
        "user_preferences",
        sa.Column(
            "user_id",
            sa.Uuid(),
            nullable=False,
        ),
        sa.Column(
            "appearance",
            sa.Enum(
                "dark",
                "light",
                "system",
                name="appearancepreference",
                native_enum=False,
                create_constraint=True,
                length=10,
            ),
            server_default="dark",
            nullable=False,
        ),
        sa.Column(
            "language",
            sa.Enum(
                "en",
                name="languagepreference",
                native_enum=False,
                create_constraint=True,
                length=10,
            ),
            server_default="en",
            nullable=False,
        ),
        sa.Column(
            "distance_unit",
            sa.Enum(
                "km",
                "mi",
                name="distanceunit",
                native_enum=False,
                create_constraint=True,
                length=2,
            ),
            server_default="km",
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("user_id"),
    )


def downgrade() -> None:
    """Remove persistent per-user preferences."""

    op.drop_table("user_preferences")
