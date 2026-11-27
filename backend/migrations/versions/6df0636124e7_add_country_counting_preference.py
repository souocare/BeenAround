"""add country counting preference

Revision ID: 6df0636124e7
Revises: cce104715acd
Create Date: 2026-11-25 20:28:50.325673

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '6df0636124e7'
down_revision: Union[str, Sequence[str], None] = 'cce104715acd'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Add country counting convention to user preferences."""

    with op.batch_alter_table("user_preferences") as batch_op:
        batch_op.add_column(
            sa.Column(
                "country_counting_system",
                sa.Enum(
                    "un195",
                    "un197",
                    "all_territories",
                    name="countrycountingsystem",
                    native_enum=False,
                    create_constraint=True,
                    length=20,
                ),
                server_default="un195",
                nullable=False,
            )
        )


def downgrade() -> None:
    """Remove the country counting convention and its constraint."""

    with op.batch_alter_table("user_preferences") as batch_op:
        batch_op.drop_constraint(
            "countrycountingsystem",
            type_="check",
        )

        batch_op.drop_column("country_counting_system")
