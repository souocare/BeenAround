"""Application service for user-specific continent assignments."""

from dataclasses import dataclass
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.country import Country
from app.repositories.user_continent_overrides import (
    UserContinentOverrideRepository,
)
from app.services.continent_assignment_policy import (
    CONTINENT_ASSIGNMENT_OPTIONS,
    validate_continent_assignment,
)


@dataclass(frozen=True, slots=True)
class ContinentAssignment:
    """Effective continent assignment for a configurable country."""

    country_code: str
    country_name: str
    default_continent: str
    effective_continent: str
    allowed_continents: tuple[str, ...]
    is_overridden: bool


class ContinentAssignmentCatalogError(RuntimeError):
    """The geographic catalog is inconsistent with assignment policy."""


class UserContinentAssignmentsService:
    """Manage continent assignments belonging to one user."""

    def __init__(
        self,
        *,
        session: Session,
        repository: UserContinentOverrideRepository,
    ) -> None:
        self._session = session
        self._repository = repository

    def list_assignments(
        self,
        *,
        user_id: UUID,
    ) -> list[ContinentAssignment]:
        """Return all configurable countries with effective assignments."""

        countries = self._load_configurable_countries()

        overrides = {
            override.country_code: override.continent
            for override in self._repository.list_by_user(
                user_id=user_id,
            )
        }

        return [
            self._build_assignment(
                country=country,
                override_continent=overrides.get(country.code),
            )
            for country in countries
        ]

    def set_assignment(
        self,
        *,
        user_id: UUID,
        country_code: str,
        continent: str,
    ) -> ContinentAssignment:
        """Set a continent, removing the override when it matches default."""

        validate_continent_assignment(
            country_code=country_code,
            continent=continent,
        )

        country = self._get_configurable_country(country_code)

        try:
            if continent == country.continent:
                self._repository.delete(
                    user_id=user_id,
                    country_code=country_code,
                )
            else:
                self._repository.upsert(
                    user_id=user_id,
                    country_code=country_code,
                    continent=continent,
                )

            self._session.commit()

        except Exception:
            self._session.rollback()
            raise

        return self._build_assignment(
            country=country,
            override_continent=(None if continent == country.continent else continent),
        )

    def reset_assignment(
        self,
        *,
        user_id: UUID,
        country_code: str,
    ) -> ContinentAssignment:
        """Restore the default continent for a configurable country."""

        country = self._get_configurable_country(country_code)

        try:
            self._repository.delete(
                user_id=user_id,
                country_code=country_code,
            )

            self._session.commit()

        except Exception:
            self._session.rollback()
            raise

        return self._build_assignment(
            country=country,
            override_continent=None,
        )

    def _load_configurable_countries(self) -> list[Country]:
        """Load the catalog entries allowed by the assignment policy."""

        country_codes = tuple(CONTINENT_ASSIGNMENT_OPTIONS)

        countries = list(
            self._session.scalars(
                select(Country).where(Country.code.in_(country_codes)).order_by(Country.name)
            ).all()
        )

        found_codes = {country.code for country in countries}

        missing_codes = set(country_codes) - found_codes

        if missing_codes:
            raise ContinentAssignmentCatalogError(
                "Missing configurable countries in catalog: " + ", ".join(sorted(missing_codes))
            )

        return countries

    def _get_configurable_country(
        self,
        country_code: str,
    ) -> Country:
        """Return a configurable country and validate catalog consistency."""

        # Use the policy as the source of truth for configurable countries.
        if country_code not in CONTINENT_ASSIGNMENT_OPTIONS:
            from app.services.continent_assignment_policy import (
                ContinentAssignmentError,
            )

            raise ContinentAssignmentError(
                f"Country {country_code} does not support continent overrides."
            )

        country = self._session.get(Country, country_code)

        if country is None:
            raise ContinentAssignmentCatalogError(
                f"Configurable country {country_code} is missing from catalog."
            )

        if country.continent not in CONTINENT_ASSIGNMENT_OPTIONS[country_code]:
            raise ContinentAssignmentCatalogError(
                f"Invalid default continent for country {country_code}."
            )

        return country

    @staticmethod
    def _build_assignment(
        *,
        country: Country,
        override_continent: str | None,
    ) -> ContinentAssignment:
        """Build the effective assignment without modifying catalog data."""

        allowed = CONTINENT_ASSIGNMENT_OPTIONS[country.code]

        if country.continent not in allowed:
            raise ContinentAssignmentCatalogError(
                f"Invalid default continent for country {country.code}."
            )

        if override_continent is not None and override_continent not in allowed:
            raise ContinentAssignmentCatalogError(
                f"Invalid persisted override for country {country.code}."
            )

        is_overridden = override_continent is not None and override_continent != country.continent

        return ContinentAssignment(
            country_code=country.code,
            country_name=country.name,
            default_continent=country.continent,
            effective_continent=(override_continent if is_overridden else country.continent),
            allowed_continents=tuple(sorted(allowed)),
            is_overridden=is_overridden,
        )
