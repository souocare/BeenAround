"""allow nullable user display name

Revision ID: 9ad5d0b8f551
Revises: a40699dd94cf
Create Date: 2026-11-24 17:59:20.100328

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '9ad5d0b8f551'
down_revision: Union[str, Sequence[str], None] = 'a40699dd94cf'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


from alembic import op
import sqlalchemy as sa


def upgrade() -> None:
    """Allow user accounts without a display name."""

    with op.batch_alter_table("users") as batch_op:
        batch_op.alter_column(
            "display_name",
            existing_type=sa.String(length=100),
            existing_nullable=False,
            nullable=True,
        )


def downgrade() -> None:
    """Restore the requirement for a display name."""

    connection = op.get_bind()

    missing_names = connection.execute(
        sa.text(
            """
            SELECT COUNT(*)
            FROM users
            WHERE display_name IS NULL
            """
        )
    ).scalar_one()

    if missing_names:
        raise RuntimeError(
            "Cannot downgrade: some users have no display name."
        )

    with op.batch_alter_table("users") as batch_op:
        batch_op.alter_column(
            "display_name",
            existing_type=sa.String(length=100),
            existing_nullable=True,
            nullable=False,
        )