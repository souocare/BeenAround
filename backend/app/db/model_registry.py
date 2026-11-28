"""Central registration of BeenAround ORM models.

Import this module before operations that require the complete ORM
metadata, such as Alembic migrations and database schema creation.
"""

from app.models import (
    airline,
    airport,
    auth_session,
    city,
    city_visit,
    country,
    country_visit,
    flight,
    instance_settings,
    residence,
    trip,
    trip_city_visit,
    trip_country_visit,
    trip_flight,
    user,
    user_continent_override,
    user_preferences,
    wishlist_entry,
)

__all__ = [
    "airline",
    "airport",
    "auth_session",
    "city",
    "city_visit",
    "country",
    "country_visit",
    "flight",
    "instance_settings",
    "residence",
    "trip",
    "trip_city_visit",
    "trip_country_visit",
    "trip_flight",
    "user",
    "user_continent_override",
    "user_preferences",
    "wishlist_entry",
]