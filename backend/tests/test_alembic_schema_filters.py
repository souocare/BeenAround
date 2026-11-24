"""Tests for Alembic schema comparison filters."""

import pytest

from migrations.schema_filters import (
    FTS_MANAGED_TABLES,
    include_schema_object_name,
)


@pytest.mark.parametrize(
    "table_name",
    sorted(FTS_MANAGED_TABLES),
)
def test_fts_managed_tables_are_excluded(
    table_name: str,
) -> None:
    """SQLite FTS tables must not appear as removal candidates."""

    assert (
        include_schema_object_name(
            name=table_name,
            type_="table",
            parent_names={},
        )
        is False
    )


@pytest.mark.parametrize(
    "table_name",
    [
        "users",
        "trips",
        "country_visits",
        "city_visits",
        "flights",
        "airports",
        "airports_fts_statistics",
        "unexpected_table",
    ],
)
def test_regular_tables_remain_included(
    table_name: str,
) -> None:
    """Unmanaged tables must remain visible to Alembic."""

    assert (
        include_schema_object_name(
            name=table_name,
            type_="table",
            parent_names={},
        )
        is True
    )


@pytest.mark.parametrize(
    "object_type",
    [
        "index",
        "unique_constraint",
        "foreign_key_constraint",
        "column",
    ],
)
def test_non_table_objects_remain_included(
    object_type: str,
) -> None:
    """The FTS exclusion must not suppress other schema objects."""

    assert (
        include_schema_object_name(
            name="airports_fts",
            type_=object_type,
            parent_names={},
        )
        is True
    )


def test_none_name_is_not_excluded() -> None:
    """Schema-level objects with no name remain included."""

    assert (
        include_schema_object_name(
            name=None,
            type_="schema",
            parent_names={},
        )
        is True
    )
