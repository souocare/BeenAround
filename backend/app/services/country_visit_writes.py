"""Transactional write operations for country visits."""

from uuid import UUID

from sqlalchemy import Engine

from app.db.write_transactions import sqlite_write_session

from app.domain.city_country_visit_association import (
    VisitDateRange,
    validate_city_country_association,
)

from app.domain.visit_dates import (
    DatePrecision,
    resolve_partial_visit_update,
)

from app.models.country_visit import CountryVisit

from app.repositories.city_visits import CityVisitRepository
from app.repositories.country_visits import CountryVisitRepository
from app.repositories.countries import CountryRepository

from app.schemas.country_visits import CountryVisitUpdate


class CountryVisitNotFound(Exception):
    """The country visit does not exist or is not owned by the user."""


class CountryDestinationNotFound(Exception):
    """The requested country does not exist."""


class InvalidCountryVisitUpdate(Exception):
    """The requested update violates country visit domain rules."""


def update_country_visit_record(
    *,
    engine: Engine,
    user_id: UUID,
    visit_id: UUID,
    payload: CountryVisitUpdate,
) -> CountryVisit:
    """Update an owned country visit in one SQLite write transaction.

    All associated city visits are validated against the proposed
    country visit state before any changes are persisted.

    BEGIN IMMEDIATE prevents cooperating SQLite writers from
    changing related records between validation and persistence.
    """

    with sqlite_write_session(engine) as session:
        repository = CountryVisitRepository(session)

        # -----------------------------------------------------
        # 1. Load owned country visit
        # -----------------------------------------------------

        visit = repository.get_for_user(
            visit_id=visit_id,
            user_id=user_id,
        )

        if visit is None:
            raise CountryVisitNotFound("Country visit not found.")

        changes = payload.model_dump(
            exclude_unset=True,
        )

        country_code = changes.get(
            "country_code",
            visit.country_code,
        )

        # -----------------------------------------------------
        # 2. Resolve the proposed date range
        # -----------------------------------------------------

        try:
            (
                started_on,
                started_on_precision,
                ended_on,
                ended_on_precision,
            ) = resolve_partial_visit_update(
                current_started_on=visit.started_on,
                current_started_on_precision=(
                    DatePrecision(visit.started_on_precision)
                    if visit.started_on_precision is not None
                    else None
                ),
                current_ended_on=visit.ended_on,
                current_ended_on_precision=(
                    DatePrecision(visit.ended_on_precision)
                    if visit.ended_on_precision is not None
                    else None
                ),
                changes=changes,
            )

        except ValueError as error:
            raise InvalidCountryVisitUpdate(str(error)) from error

        # -----------------------------------------------------
        # 3. Validate the requested country
        # -----------------------------------------------------

        if "country_code" in changes:
            country = CountryRepository(session).get_by_code(country_code)

            if country is None:
                raise CountryDestinationNotFound("Country not found.")

            country_code = country.code

        # -----------------------------------------------------
        # 4. Validate all associated city visits
        # -----------------------------------------------------

        associated_cities = CityVisitRepository(session).list_for_country_visit(
            country_visit_id=visit.id,
            user_id=user_id,
        )

        proposed_country_dates = VisitDateRange(
            started_on=started_on,
            started_on_precision=started_on_precision,
            ended_on=ended_on,
            ended_on_precision=ended_on_precision,
        )

        for city_visit, city_country_code in associated_cities:
            city_dates = VisitDateRange(
                started_on=city_visit.started_on,
                started_on_precision=DatePrecision(city_visit.started_on_precision),
                ended_on=city_visit.ended_on,
                ended_on_precision=DatePrecision(city_visit.ended_on_precision),
            )

            try:
                validate_city_country_association(
                    city_country_code=city_country_code,
                    country_visit_country_code=country_code,
                    city_dates=city_dates,
                    country_dates=proposed_country_dates,
                )

            except ValueError as error:
                raise InvalidCountryVisitUpdate(str(error)) from error

        # -----------------------------------------------------
        # 5. Persist without committing independently
        # -----------------------------------------------------

        updated = repository.update(
            visit=visit,
            country_code=country_code,
            started_on=started_on,
            started_on_precision=started_on_precision,
            ended_on=ended_on,
            ended_on_precision=ended_on_precision,
            commit=False,
        )

        session.refresh(updated)

        return updated
