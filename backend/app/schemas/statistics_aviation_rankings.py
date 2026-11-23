"""Response schemas for personal aviation rankings."""

from pydantic import BaseModel, Field


class AviationAirportDestination(BaseModel):
    """Airport identification used by aviation statistics."""

    airport_id: int
    airport_name: str
    airport_code: str

    country_code: str | None = None


class AviationAirportRanking(AviationAirportDestination):
    """Airport ranked by completed-flight movements."""

    movement_count: int = Field(ge=1)


class AviationAirlineRanking(BaseModel):
    """Airline ranked by completed-flight count."""

    airline_name: str
    flight_count: int = Field(ge=1)


class AviationRouteRanking(BaseModel):
    """Undirected airport connection ranked by completed flights."""

    first_airport: AviationAirportDestination
    second_airport: AviationAirportDestination

    flight_count: int = Field(ge=1)


class AviationRankingsResponse(BaseModel):
    """Top aviation rankings for the authenticated user."""

    airports: list[AviationAirportRanking] = Field(
        default_factory=list,
    )

    airlines: list[AviationAirlineRanking] = Field(
        default_factory=list,
    )

    routes: list[AviationRouteRanking] = Field(
        default_factory=list,
    )
