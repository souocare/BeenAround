from fastapi import APIRouter

from app.api.account import router as account_router
from app.api.admin import router as admin_router
from app.api.airlines import router as airlines_router
from app.api.airports import router as airports_router
from app.api.auth import router as auth_router
from app.api.cities import router as cities_router
from app.api.city_visits import router as city_visits_router
from app.api.countries import router as countries_router
from app.api.country_visits import router as country_visits_router
from app.api.flights import router as flights_router
from app.api.instance import router as instance_router
from app.api.residences import router as residences_router
from app.api.setup import router as setup_router
from app.api.statistics import router as statistics_router
from app.api.trip_associations import router as trip_associations_router
from app.api.trips import router as trips_router
from app.api.wishlist_entries import router as wishlist_router
from app.core.version import API_PREFIX

api_router = APIRouter(prefix=API_PREFIX)

api_router.include_router(setup_router)
api_router.include_router(instance_router)
api_router.include_router(auth_router)
api_router.include_router(countries_router)
api_router.include_router(country_visits_router)
api_router.include_router(cities_router)
api_router.include_router(city_visits_router)
api_router.include_router(residences_router)
api_router.include_router(wishlist_router)
api_router.include_router(trips_router)
api_router.include_router(trip_associations_router)
api_router.include_router(airports_router)
api_router.include_router(airlines_router)
api_router.include_router(flights_router)
api_router.include_router(statistics_router)
api_router.include_router(account_router)
api_router.include_router(admin_router)


@api_router.get("/health")
def health_check() -> dict[str, str]:
    return {"status": "healthy"}
