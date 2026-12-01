"""Add portable identity to personal records.

Revision ID: c8f21e7b4a63
Revises: a779c6655743
Create Date: 2026-12-01
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op


revision: str = "c8f21e7b4a63"
down_revision: str | Sequence[str] | None = "a779c6655743"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


TABLES = (
    "country_visits",
    "city_visits",
    "flights",
    "trips",
    "residences",
    "wishlist_entries",
)


def upgrade() -> None:
    """Introduce stable portable identities without changing record IDs."""

    connection = op.get_bind()

    # Add nullable columns so existing records remain valid.
    for table in TABLES:
        op.add_column(
            table,
            sa.Column(
                "portable_id",
                sa.Uuid(as_uuid=True),
                nullable=True,
            ),
        )

    # Preserve the identities used by existing version 1 exports.
    for table in TABLES:
        connection.execute(
            sa.text(
                f"""
                UPDATE {table}
                SET portable_id = id
                """
            )
        )

    # Verify the backfill before enforcing the new constraints.
    for table in TABLES:
        missing = connection.execute(
            sa.text(
                f"""
                SELECT COUNT(*)
                FROM {table}
                WHERE portable_id IS NULL
                   OR portable_id != id
                """
            )
        ).scalar_one()

        if missing:
            raise RuntimeError(
                f"Portable identity backfill failed for {table}."
            )

    # Enforce ownership-scoped uniqueness and non-nullability.
    for table in TABLES:
        with op.batch_alter_table(table) as batch_op:
            batch_op.alter_column(
                "portable_id",
                existing_type=sa.Uuid(as_uuid=True),
                existing_nullable=True,
                nullable=False,
            )

            batch_op.create_unique_constraint(
                f"uq_{table}_user_portable_id",
                ["user_id", "portable_id"],
            )


def downgrade() -> None:
    """Remove portable identities while preserving internal record IDs."""

    for table in reversed(TABLES):
        with op.batch_alter_table(table) as batch_op:
            batch_op.drop_constraint(
                f"uq_{table}_user_portable_id",
                type_="unique",
            )

            batch_op.drop_column("portable_id")