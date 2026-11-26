"""create user continent overrides

Revision ID: b708dc362b9d
Revises: 6df0636124e7
Create Date: 2026-11-26 04:36:45.485346

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'b708dc362b9d'
down_revision: Union[str, Sequence[str], None] = '6df0636124e7'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Create user-specific continent overrides."""

    op.create_table(
        "user_continent_overrides",
        sa.Column(
            "user_id",
            sa.Uuid(),
            nullable=False,
        ),
        sa.Column(
            "country_code",
            sa.String(length=2),
            nullable=False,
        ),
        sa.Column(
            "continent",
            sa.String(length=20),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["country_code"],
            ["countries.code"],
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint(
            "user_id",
            "country_code",
        ),
    )


def downgrade() -> None:
    """Remove user-specific continent overrides."""

    op.drop_table("user_continent_overrides")
