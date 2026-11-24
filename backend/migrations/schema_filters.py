"""Schema comparison filters for Alembic autogeneration."""

FTS_MANAGED_TABLES = frozenset(
    {
        "airports_fts",
        "airports_fts_config",
        "airports_fts_data",
        "airports_fts_docsize",
        "airports_fts_idx",
    }
)


def include_schema_object_name(
    name: str | None,
    type_: str,
    parent_names: dict[str, str],
) -> bool:
    """Exclude only manually managed SQLite FTS tables.

    Alembic must continue comparing all ordinary application
    tables, indexes and constraints.
    """
    if type_ == "table" and name in FTS_MANAGED_TABLES:
        return False

    return True
