"""Persistent per-user application preferences."""

from enum import StrEnum
from uuid import UUID

from sqlalchemy import Enum, ForeignKey, Uuid
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class AppearancePreference(StrEnum):
    DARK = "dark"
    LIGHT = "light"
    SYSTEM = "system"


class LanguagePreference(StrEnum):
    ENGLISH = "en"


class DistanceUnit(StrEnum):
    KILOMETERS = "km"
    MILES = "mi"


class CountryCountingSystem(StrEnum):
    """User-selected country counting convention."""

    UN_195 = "un195"
    UN_197 = "un197"
    ALL_TERRITORIES = "all_territories"


class UserPreferences(Base):
    """Application preferences belonging to a single user."""

    __tablename__ = "user_preferences"

    user_id: Mapped[UUID] = mapped_column(
        Uuid(as_uuid=True),
        ForeignKey("users.id", ondelete="CASCADE"),
        primary_key=True,
    )

    appearance: Mapped[AppearancePreference] = mapped_column(
        Enum(
            AppearancePreference,
            values_callable=lambda enum_type: [member.value for member in enum_type],
            native_enum=False,
            length=10,
            create_constraint=True,
            name="appearancepreference",
        ),
        nullable=False,
        default=AppearancePreference.DARK,
        server_default=AppearancePreference.DARK.value,
    )

    language: Mapped[LanguagePreference] = mapped_column(
        Enum(
            LanguagePreference,
            values_callable=lambda enum_type: [member.value for member in enum_type],
            native_enum=False,
            length=10,
            create_constraint=True,
            name="languagepreference",
        ),
        nullable=False,
        default=LanguagePreference.ENGLISH,
        server_default=LanguagePreference.ENGLISH.value,
    )

    distance_unit: Mapped[DistanceUnit] = mapped_column(
        Enum(
            DistanceUnit,
            values_callable=lambda enum_type: [member.value for member in enum_type],
            native_enum=False,
            length=2,
            create_constraint=True,
            name="distanceunit",
        ),
        nullable=False,
        default=DistanceUnit.KILOMETERS,
        server_default=DistanceUnit.KILOMETERS.value,
    )

    country_counting_system: Mapped[CountryCountingSystem] = mapped_column(
        Enum(
            CountryCountingSystem,
            values_callable=lambda enum_type: [member.value for member in enum_type],
            native_enum=False,
            length=20,
            create_constraint=True,
            name="countrycountingsystem",
        ),
        nullable=False,
        default=CountryCountingSystem.UN_195,
        server_default=CountryCountingSystem.UN_195.value,
    )
