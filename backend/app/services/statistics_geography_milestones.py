"""Personal geographic milestones derived from explicit visits."""

from collections import defaultdict
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.domain.geographic_milestones import (
    DatedVisit,
    DestinationVisits,
    MilestoneSelection,
    MilestoneStatus,
    select_first_destination,
    select_latest_new_destination,
)
from app.domain.visit_dates import DatePrecision

from app.models.city import City
from app.models.city_visit import CityVisit
from app.models.country import Country
from app.models.country_visit import CountryVisit

from app.schemas.statistics_geography_milestones import (
    CityMilestone,
    CityMilestoneDestination,
    CountryMilestone,
    CountryMilestoneDestination,
    GeographyMilestonesResponse,
)


def _country_visits(
    *,
    session: Session,
    user_id: UUID,
) -> tuple[
    tuple[DestinationVisits, ...],
    dict[str, CountryMilestoneDestination],
]:
    """Load and group explicit country visits belonging to one user."""

    rows = session.execute(
        select(
            CountryVisit.country_code,
            Country.name,
            CountryVisit.started_on,
            CountryVisit.started_on_precision,
        )
        .select_from(CountryVisit)
        .join(
            Country,
            Country.code == CountryVisit.country_code,
        )
        .where(
            CountryVisit.user_id == user_id,
        )
    ).all()

    visits_by_country: dict[str, list[DatedVisit]] = defaultdict(list)

    destinations: dict[str, CountryMilestoneDestination] = {}

    for country_code, country_name, started_on, precision in rows:
        visits_by_country[country_code].append(
            DatedVisit(
                started_on=started_on,
                precision=DatePrecision(precision),
            )
        )

        destinations[country_code] = CountryMilestoneDestination(
            country_code=country_code,
            country_name=country_name,
        )

    grouped_visits = tuple(
        DestinationVisits(
            destination_id=country_code,
            visits=tuple(visits),
        )
        for country_code, visits in visits_by_country.items()
    )

    return grouped_visits, destinations


def _city_visits(
    *,
    session: Session,
    user_id: UUID,
) -> tuple[
    tuple[DestinationVisits, ...],
    dict[int, CityMilestoneDestination],
]:
    """Load and group explicit city visits belonging to one user."""

    rows = session.execute(
        select(
            City.id,
            City.name,
            Country.code,
            Country.name,
            CityVisit.started_on,
            CityVisit.started_on_precision,
        )
        .select_from(CityVisit)
        .join(
            City,
            City.id == CityVisit.city_id,
        )
        .join(
            Country,
            Country.code == City.country_code,
        )
        .where(
            CityVisit.user_id == user_id,
        )
    ).all()

    visits_by_city: dict[int, list[DatedVisit]] = defaultdict(list)

    destinations: dict[int, CityMilestoneDestination] = {}

    for (
        city_id,
        city_name,
        country_code,
        country_name,
        started_on,
        precision,
    ) in rows:
        visits_by_city[city_id].append(
            DatedVisit(
                started_on=started_on,
                precision=DatePrecision(precision),
            )
        )

        destinations[city_id] = CityMilestoneDestination(
            city_id=city_id,
            city_name=city_name,
            country_code=country_code,
            country_name=country_name,
        )

    grouped_visits = tuple(
        DestinationVisits(
            destination_id=city_id,
            visits=tuple(visits),
        )
        for city_id, visits in visits_by_city.items()
    )

    return grouped_visits, destinations


def _country_milestone(
    selection: MilestoneSelection,
    destinations: dict[str, CountryMilestoneDestination],
) -> CountryMilestone:
    """Convert a domain selection into a country API milestone."""

    if selection.status != MilestoneStatus.KNOWN:
        return CountryMilestone(status=selection.status)

    assert isinstance(selection.destination_id, str)
    assert selection.first_visit is not None

    first_visit = selection.first_visit

    return CountryMilestone(
        status=MilestoneStatus.KNOWN,
        destination=destinations[selection.destination_id],
        date=first_visit.recorded_date,
        precision=first_visit.recorded_precision,
        earliest_possible=first_visit.earliest,
        latest_possible=first_visit.latest,
    )


def _city_milestone(
    selection: MilestoneSelection,
    destinations: dict[int, CityMilestoneDestination],
) -> CityMilestone:
    """Convert a domain selection into a city API milestone."""

    if selection.status != MilestoneStatus.KNOWN:
        return CityMilestone(status=selection.status)

    assert isinstance(selection.destination_id, int)
    assert selection.first_visit is not None

    first_visit = selection.first_visit

    return CityMilestone(
        status=MilestoneStatus.KNOWN,
        destination=destinations[selection.destination_id],
        date=first_visit.recorded_date,
        precision=first_visit.recorded_precision,
        earliest_possible=first_visit.earliest,
        latest_possible=first_visit.latest,
    )


def get_geography_milestones(
    *,
    session: Session,
    user_id: UUID,
) -> GeographyMilestonesResponse:
    """Return chronological geographic milestones for one user."""

    country_visits, country_destinations = _country_visits(
        session=session,
        user_id=user_id,
    )

    city_visits, city_destinations = _city_visits(
        session=session,
        user_id=user_id,
    )

    first_country = select_first_destination(country_visits)

    latest_new_country = select_latest_new_destination(country_visits)

    first_city = select_first_destination(city_visits)

    latest_new_city = select_latest_new_destination(city_visits)

    return GeographyMilestonesResponse(
        first_country=_country_milestone(
            first_country,
            country_destinations,
        ),
        latest_new_country=_country_milestone(
            latest_new_country,
            country_destinations,
        ),
        first_city=_city_milestone(
            first_city,
            city_destinations,
        ),
        latest_new_city=_city_milestone(
            latest_new_city,
            city_destinations,
        ),
    )
