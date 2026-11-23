"""Response schemas for personal statistics highlights."""

from pydantic import BaseModel, Field


class MostVisitedCountry(BaseModel):
    """Country with the highest number of explicit visits."""

    country_code: str
    country_name: str
    visit_count: int = Field(ge=1)


class MostVisitedCity(BaseModel):
    """City with the highest number of explicit visits."""

    city_id: int
    city_name: str
    country_code: str
    visit_count: int = Field(ge=1)


class GeographyHighlights(BaseModel):
    """Geographic highlights for one authenticated user."""

    most_visited_country: MostVisitedCountry | None = None
    most_visited_city: MostVisitedCity | None = None
    countries_lived_in: int = Field(ge=0)


from uuid import UUID


class MostUsedAirport(BaseModel):
    """Airport with the most movements in completed flights."""

    airport_id: int
    airport_name: str
    country_code: str
    iata_code: str | None = None
    icao_code: str | None = None
    movement_count: int = Field(ge=1)


class MostFlownAirline(BaseModel):
    """Airline name with the most completed flights."""

    airline_name: str
    flight_count: int = Field(ge=1)


class LongestFlight(BaseModel):
    """Completed flight with the greatest estimated geographic distance."""

    flight_id: UUID
    departure_airport_code: str
    arrival_airport_code: str
    distance_km: float = Field(ge=0)


class AviationHighlights(BaseModel):
    """Aviation highlights for one authenticated user."""

    most_used_airport: MostUsedAirport | None = None
    most_flown_airline: MostFlownAirline | None = None
    longest_flight: LongestFlight | None = None


class MostDestinationsTrip(BaseModel):
    """Trip with the highest number of distinct associated destinations."""

    trip_id: UUID
    trip_name: str
    destination_count: int = Field(ge=1)


class MostFlightsTrip(BaseModel):
    """Trip with the highest number of explicitly associated flights."""

    trip_id: UUID
    trip_name: str
    flight_count: int = Field(ge=1)


class LongestTrip(BaseModel):
    """Trip with the longest known day-precision duration."""

    trip_id: UUID
    trip_name: str
    duration_days: int = Field(ge=1)


class TripsHighlights(BaseModel):
    """Highlights calculated from a user's Trips."""

    most_destinations_trip: MostDestinationsTrip | None = None
    most_flights_trip: MostFlightsTrip | None = None
    longest_trip: LongestTrip | None = None


class StatisticsHighlightsResponse(BaseModel):
    """Personal statistics highlights grouped by domain."""

    geography: GeographyHighlights
    aviation: AviationHighlights
    trips: TripsHighlights
