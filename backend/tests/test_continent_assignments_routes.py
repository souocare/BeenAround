"""Tests for continent assignment route registration."""

from fastapi.routing import APIRoute

from app.api.account import router


def test_continent_assignments_routes_are_registered() -> None:
    """Account router exposes the expected continent assignment operations."""

    routes = {
        (route.path, method)
        for route in router.routes
        if isinstance(route, APIRoute)
        for method in route.methods
    }

    assert (
        "/account/continent-assignments",
        "GET",
    ) in routes

    assert (
        "/account/continent-assignments/{country_code}",
        "PUT",
    ) in routes

    assert (
        "/account/continent-assignments/{country_code}",
        "DELETE",
    ) in routes
