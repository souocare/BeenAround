from collections.abc import Generator
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session
from sqlalchemy import select
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from app.models.auth_session import AuthSession
from app.core.access_tokens import AccessTokenService
from app.core.config import Settings, get_settings
from app.core.security import hash_password
from app.core.session_credentials import hash_session_credential
from app.db.base import Base
from app.db.session import create_database_engine, get_db
from app.main import create_app
from app.models.auth_session import AuthSessionType
from app.models.user import User
from app.repositories.auth_sessions import AuthSessionRepository
from app.services.auth_sessions import AuthSessionService


TEST_PASSWORD = "correct-password-123"


@pytest.fixture
def auth_client(
    tmp_path: Path,
) -> Generator[tuple[TestClient, Session], None, None]:
    engine = create_database_engine(f"sqlite:///{tmp_path / 'auth_api.db'}")

    Base.metadata.create_all(engine)

    with Session(engine) as session:
        user = User(
            username="goncalo",
            email="goncalo@example.com",
            display_name="Gonçalo",
            password_hash=hash_password(TEST_PASSWORD),
        )
        session.add(user)
        session.commit()

        settings = Settings(
            _env_file=None,
            environment="development",
            csrf_allowed_origins=["http://testserver"],
            secret_key="beenaround-test-secret-key-32-bytes-minimum",
        )

        app = create_app(settings=settings)

        def override_get_db() -> Generator[Session, None, None]:
            with Session(engine) as request_session:
                yield request_session

        app.dependency_overrides[get_db] = override_get_db
        app.dependency_overrides[get_settings] = lambda: settings

        with TestClient(app) as client:
            yield client, session

        app.dependency_overrides.clear()

    engine.dispose()


def mobile_login_headers(client: TestClient) -> dict[str, str]:
    """Authenticate a Mobile client and return Bearer headers."""

    response = client.post(
        "/api/v1/auth/mobile/login",
        headers={
            "Origin": "http://testserver",
        },
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    return {
        "Authorization": f"Bearer {response.json()['access_token']}",
    }


def test_login_returns_user_and_sets_httponly_cookie(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    body = response.json()

    assert body["user"]["username"] == "goncalo"
    assert body["user"]["display_name"] == "Gonçalo"
    assert "password_hash" not in str(body)
    assert "credential" not in str(body)

    cookie = response.headers["set-cookie"]

    assert "beenaround_session=" in cookie
    assert "httponly" in cookie.lower()
    assert "samesite=lax" in cookie.lower()
    assert "path=/api/v1" in cookie.lower()
    assert response.headers["cache-control"] == "no-store"


def test_login_creates_persistent_web_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    credential = client.cookies.get("beenaround_session")

    assert credential is not None

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    auth_session = service.resolve(credential)

    assert auth_session is not None
    assert auth_session.session_type == AuthSessionType.WEB
    assert auth_session.credential_hash != credential


def test_login_rejects_invalid_password(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": "wrong-password",
        },
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Invalid credentials."
    assert "beenaround_session" not in response.headers.get("set-cookie", "")


def test_login_rejects_unknown_user(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "unknown",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Invalid credentials."


def test_login_accepts_email_case_insensitively(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "  GONCALO@EXAMPLE.COM  ",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200


def test_login_does_not_return_session_credential_in_json(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    credential = client.cookies.get("beenaround_session")

    assert credential is not None
    assert credential not in response.text


def test_me_requires_authentication(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.get("/api/v1/auth/me")

    assert response.status_code == 401


def test_me_returns_authenticated_user(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    response = client.get("/api/v1/auth/me")

    assert response.status_code == 200
    assert response.json()["username"] == "goncalo"
    assert "password_hash" not in response.json()


def test_logout_revokes_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    credential = client.cookies.get("beenaround_session")

    assert credential is not None

    logout_response = client.post(
        "/api/v1/auth/logout",
        headers={"Origin": "http://testserver"},
    )

    assert logout_response.status_code == 204
    assert "beenaround_session" not in client.cookies

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    assert session_service.resolve(credential) is None


def test_revoked_session_cannot_access_me(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    credential = client.cookies.get("beenaround_session")

    assert credential is not None

    client.post(
        "/api/v1/auth/logout",
        headers={"Origin": "http://testserver"},
    )

    response = client.get(
        "/api/v1/auth/me",
        cookies={"beenaround_session": credential},
    )

    assert response.status_code == 401


def test_logout_requires_authentication(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/logout",
        headers={"Origin": "http://testserver"},
    )

    assert response.status_code == 401


def test_inactive_user_cannot_access_me(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    user = session.query(User).filter_by(username="goncalo").one()
    user.is_active = False
    session.commit()

    response = client.get("/api/v1/auth/me")

    assert response.status_code == 401


def test_logout_rejects_external_origin(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    response = client.post(
        "/api/v1/auth/logout",
        headers={"Origin": "https://evil.example"},
    )

    assert response.status_code == 403

    # The rejected request must not revoke the session.
    assert client.get("/api/v1/auth/me").status_code == 200


def test_logout_rejects_missing_origin_and_referer(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    response = client.post("/api/v1/auth/logout")

    assert response.status_code == 403


def test_logout_accepts_valid_referer(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    response = client.post(
        "/api/v1/auth/logout",
        headers={"Referer": "http://testserver/trips"},
    )

    assert response.status_code == 204


def test_csrf_protection_applies_to_other_endpoints(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    response = client.post(
        "/api/v1/setup",
        json={
            "username": "anotheruser",
            "display_name": "Another User",
            "password": "another-password-123",
        },
        headers={"Origin": "https://evil.example"},
    )

    assert response.status_code == 403
    assert response.json()["detail"] == "Invalid request origin."


def test_csrf_does_not_block_unauthenticated_requests(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    client.cookies.clear()

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
        headers={"Origin": "https://evil.example"},
    )

    assert response.status_code == 200


def test_mobile_session_cannot_authenticate_web_requests(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    user = session.query(User).filter_by(username="goncalo").one()

    session_service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    mobile_session = session_service.create(
        user_id=user.id,
        session_type=AuthSessionType.MOBILE,
    )

    client.cookies.set(
        "beenaround_session",
        mobile_session.credential,
        path="/api/v1",
    )

    response = client.get("/api/v1/auth/me")

    assert response.status_code == 401
    assert response.json()["detail"] == "Authentication required."


def test_mobile_login_returns_access_and_refresh_tokens(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    body = response.json()

    assert body["token_type"] == "bearer"
    assert body["expires_in"] == 900
    assert body["user"]["username"] == "goncalo"
    assert body["access_token"]
    assert body["refresh_token"]
    assert body["access_token"] != body["refresh_token"]

    assert "password_hash" not in body
    assert response.headers["cache-control"] == "no-store"

    assert "beenaround_session" not in response.headers.get("set-cookie", "")

    token_service = AccessTokenService(
        secret_key="beenaround-test-secret-key-32-bytes-minimum",
        expire_minutes=15,
    )

    claims = token_service.validate(body["access_token"])

    auth_session = AuthSessionRepository(session).get_by_id(claims.session_id)

    assert auth_session is not None
    assert auth_session.user_id == claims.user_id
    assert auth_session.session_type == AuthSessionType.MOBILE
    assert auth_session.credential_hash == hash_session_credential(body["refresh_token"])


def test_mobile_login_rejects_invalid_password(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": "wrong-password",
        },
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Invalid credentials."


def test_mobile_login_rejects_unknown_user(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "unknown",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "Invalid credentials."


def test_mobile_login_accepts_email_case_insensitively(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "  GONCALO@EXAMPLE.COM  ",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200


def test_mobile_login_does_not_create_web_cookie(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200
    assert "beenaround_session" not in client.cookies

    me_response = client.get("/api/v1/auth/me")

    assert me_response.status_code == 401


def test_mobile_me_requires_bearer_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.get("/api/v1/auth/mobile/me")

    assert response.status_code == 401
    assert response.headers["www-authenticate"] == "Bearer"


def test_mobile_me_returns_authenticated_user(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.get(
        "/api/v1/auth/mobile/me",
        headers=mobile_login_headers(client),
    )

    assert response.status_code == 200
    assert response.json()["username"] == "goncalo"
    assert "password_hash" not in response.json()


def test_mobile_me_rejects_invalid_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.get(
        "/api/v1/auth/mobile/me",
        headers={"Authorization": "Bearer invalid-token"},
    )

    assert response.status_code == 401


def test_mobile_me_rejects_revoked_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    headers = mobile_login_headers(client)
    token = headers["Authorization"].removeprefix("Bearer ")

    token_service = AccessTokenService(
        secret_key="beenaround-test-secret-key-32-bytes-minimum",
        expire_minutes=15,
    )

    claims = token_service.validate(token)

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    assert service.revoke(session_id=claims.session_id)

    response = client.get(
        "/api/v1/auth/mobile/me",
        headers=headers,
    )

    assert response.status_code == 401


def test_mobile_me_rejects_web_session_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    web_login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert web_login_response.status_code == 200

    user = session.query(User).filter_by(username="goncalo").one()

    web_session_credential = client.cookies.get("beenaround_session")

    assert web_session_credential is not None

    web_session = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    ).resolve(web_session_credential)

    assert web_session is not None

    token = AccessTokenService(
        secret_key="beenaround-test-secret-key-32-bytes-minimum",
        expire_minutes=15,
    ).create(
        user_id=user.id,
        session_id=web_session.id,
    )

    response = client.get(
        "/api/v1/auth/mobile/me",
        headers={"Authorization": f"Bearer {token}"},
    )

    assert response.status_code == 401


def test_mobile_me_rejects_inactive_user(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    headers = mobile_login_headers(client)

    user = session.query(User).filter_by(username="goncalo").one()
    user.is_active = False
    session.commit()

    response = client.get(
        "/api/v1/auth/mobile/me",
        headers=headers,
    )

    assert response.status_code == 401


def test_web_me_does_not_accept_mobile_bearer_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    headers = mobile_login_headers(client)

    response = client.get(
        "/api/v1/auth/me",
        headers=headers,
    )

    assert response.status_code == 401


def test_mobile_refresh_rotates_tokens(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    original = login_response.json()

    response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": original["refresh_token"],
        },
    )

    assert response.status_code == 200

    refreshed = response.json()

    assert refreshed["access_token"]
    assert refreshed["refresh_token"] != original["refresh_token"]
    assert refreshed["token_type"] == "bearer"
    assert refreshed["expires_in"] == 900
    assert response.headers["cache-control"] == "no-store"

    token_service = AccessTokenService(
        secret_key="beenaround-test-secret-key-32-bytes-minimum",
        expire_minutes=15,
    )

    original_claims = token_service.validate(original["access_token"])
    refreshed_claims = token_service.validate(refreshed["access_token"])

    assert refreshed_claims.user_id == original_claims.user_id
    assert refreshed_claims.session_id == original_claims.session_id

    auth_session = AuthSessionRepository(session).get_by_id(
        refreshed_claims.session_id,
    )

    assert auth_session is not None
    assert auth_session.credential_hash == hash_session_credential(
        refreshed["refresh_token"],
    )


def test_mobile_refresh_rejects_reused_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    original_refresh_token = login_response.json()["refresh_token"]

    first_response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": original_refresh_token,
        },
    )

    assert first_response.status_code == 200

    second_response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": original_refresh_token,
        },
    )

    assert second_response.status_code == 401
    assert second_response.json()["detail"] == "Invalid refresh token."


def test_mobile_refresh_rejects_unknown_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": "unknown-refresh-token",
        },
    )

    assert response.status_code == 401


def test_mobile_refresh_rejects_web_session_credential(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    web_credential = client.cookies.get("beenaround_session")

    assert web_credential is not None

    response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": web_credential,
        },
        headers={"Origin": "http://testserver"},
    )

    assert response.status_code == 401


def test_mobile_refresh_rejects_missing_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={},
    )

    assert response.status_code == 422


def test_mobile_refresh_does_not_set_web_cookie(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    refresh_response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": login_response.json()["refresh_token"],
        },
    )

    assert refresh_response.status_code == 200
    assert "beenaround_session" not in refresh_response.headers.get(
        "set-cookie",
        "",
    )


def test_mobile_logout_revokes_session_and_access_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    tokens = login_response.json()

    headers = {
        "Authorization": f"Bearer {tokens['access_token']}",
    }

    before_logout = client.get(
        "/api/v1/auth/mobile/me",
        headers=headers,
    )

    assert before_logout.status_code == 200

    logout_response = client.post(
        "/api/v1/auth/mobile/logout",
        json={
            "refresh_token": tokens["refresh_token"],
        },
    )

    assert logout_response.status_code == 204
    assert logout_response.headers["cache-control"] == "no-store"

    after_logout = client.get(
        "/api/v1/auth/mobile/me",
        headers=headers,
    )

    assert after_logout.status_code == 401

    refresh_response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": tokens["refresh_token"],
        },
    )

    assert refresh_response.status_code == 401


def test_mobile_logout_is_idempotent(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    for _ in range(2):
        response = client.post(
            "/api/v1/auth/mobile/logout",
            json={
                "refresh_token": "unknown-refresh-token",
            },
        )

        assert response.status_code == 204


def test_old_refresh_token_cannot_logout_rotated_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    original = login_response.json()

    refresh_response = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": original["refresh_token"],
        },
    )

    assert refresh_response.status_code == 200

    refreshed = refresh_response.json()

    logout_response = client.post(
        "/api/v1/auth/mobile/logout",
        json={
            "refresh_token": original["refresh_token"],
        },
    )

    assert logout_response.status_code == 204

    me_response = client.get(
        "/api/v1/auth/mobile/me",
        headers={
            "Authorization": f"Bearer {refreshed['access_token']}",
        },
    )

    assert me_response.status_code == 200

    second_refresh = client.post(
        "/api/v1/auth/mobile/refresh",
        json={
            "refresh_token": refreshed["refresh_token"],
        },
    )

    assert second_refresh.status_code == 200


def test_mobile_logout_does_not_revoke_web_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    web_credential = client.cookies.get("beenaround_session")

    assert web_credential is not None

    logout_response = client.post(
        "/api/v1/auth/mobile/logout",
        json={
            "refresh_token": web_credential,
        },
        headers={"Origin": "http://testserver"},
    )

    assert logout_response.status_code == 204

    me_response = client.get("/api/v1/auth/me")

    assert me_response.status_code == 200


def test_mobile_logout_unknown_token_returns_204(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.post(
        "/api/v1/auth/mobile/logout",
        json={
            "refresh_token": "invalid-token",
        },
    )

    assert response.status_code == 204
    assert response.content == b""


def test_invalid_bearer_does_not_fallback_to_valid_web_cookie(
    auth_client: tuple[TestClient, Session],
) -> None:
    """An invalid Bearer token must not fall back to Web authentication."""

    client, _ = auth_client

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    response = client.get(
        "/api/v1/trips",
        headers={"Authorization": "Bearer invalid-token"},
    )

    assert response.status_code == 401
    assert response.headers["www-authenticate"] == "Bearer"


def test_web_cookie_requires_csrf_even_with_valid_bearer(
    auth_client: tuple[TestClient, Session],
) -> None:
    """A Web cookie must not bypass CSRF checks through a Bearer header."""

    client, _ = auth_client

    # Obtain Mobile credentials before creating a Web cookie.
    headers = mobile_login_headers(client)

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    # Both credentials are now present.
    # The Web cookie still requires an allowed origin.
    response = client.post(
        "/api/v1/trips",
        json={
            "name": "Should Not Be Created",
        },
        headers=headers,
    )

    assert response.status_code == 403
    assert response.json()["detail"] == "Invalid request origin."

    listed = client.get(
        "/api/v1/trips",
        headers=headers,
    )

    assert listed.status_code == 200
    assert listed.json()["total"] == 0


def test_web_authentication_supports_null_display_name(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    user = session.scalars(select(User).where(User.username == "goncalo")).one()
    user.display_name = None
    session.commit()

    login_response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    identity = login_response.json()["user"]

    assert identity["username"] == "goncalo"
    assert identity["display_name"] is None
    assert identity["is_admin"] is False

    assert "password_hash" not in identity
    assert "email" not in identity

    me_response = client.get("/api/v1/auth/me")

    assert me_response.status_code == 200
    assert me_response.json()["display_name"] is None


def test_mobile_authentication_supports_null_display_name(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    user = session.scalars(select(User).where(User.username == "goncalo")).one()
    user.display_name = None
    session.commit()

    login_response = client.post(
        "/api/v1/auth/mobile/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert login_response.status_code == 200

    body = login_response.json()

    assert body["user"]["username"] == "goncalo"
    assert body["user"]["display_name"] is None

    access_token = body["access_token"]

    me_response = client.get(
        "/api/v1/auth/mobile/me",
        headers={
            "Authorization": f"Bearer {access_token}",
        },
    )

    assert me_response.status_code == 200
    assert me_response.json()["display_name"] is None

    assert "password_hash" not in me_response.json()
    assert "email" not in me_response.json()


# ---------------------------------------------------------------------------
# M9.3 — Active Sessions Management
# ---------------------------------------------------------------------------

SESSIONS_URL = "/api/v1/auth/sessions"

VALID_CSRF_HEADERS = {
    "Origin": "http://testserver",
}


def login_web_session(client: TestClient) -> str:
    """Create a Web session and return its opaque cookie credential."""

    response = client.post(
        "/api/v1/auth/login",
        json={
            "login": "goncalo",
            "password": TEST_PASSWORD,
        },
    )

    assert response.status_code == 200

    credential = client.cookies.get("beenaround_session")

    assert credential is not None

    return credential


def resolve_web_session(
    session: Session,
    credential: str,
) -> AuthSession:
    """Resolve a Web credential to its persisted authentication session."""

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    auth_session = service.resolve(credential)

    assert auth_session is not None

    return auth_session


def test_sessions_list_requires_authentication(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    response = client.get(SESSIONS_URL)

    assert response.status_code == 401


def test_web_user_can_list_current_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    response = client.get(SESSIONS_URL)

    assert response.status_code == 200

    body = response.json()

    assert len(body["sessions"]) == 1

    item = body["sessions"][0]

    assert item["id"] == str(current_session.id)
    assert item["session_type"] == "web"
    assert item["is_current"] is True

    assert item["created_at"] is not None
    assert item["last_used_at"] is not None
    assert item["expires_at"] is not None

    assert "credential_hash" not in item
    assert "credential" not in item
    assert "refresh_token" not in item
    assert "access_token" not in item


def test_sessions_list_includes_web_and_mobile_sessions(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    mobile_headers = mobile_login_headers(client)

    response = client.get(SESSIONS_URL)

    assert response.status_code == 200

    sessions = response.json()["sessions"]

    assert len(sessions) == 2

    assert sessions[0]["id"] == str(current_session.id)
    assert sessions[0]["is_current"] is True

    assert {item["session_type"] for item in sessions} == {
        "web",
        "mobile",
    }

    assert sum(item["is_current"] for item in sessions) == 1

    mobile_response = client.get(
        SESSIONS_URL,
        headers=mobile_headers,
    )

    assert mobile_response.status_code == 200

    mobile_sessions = mobile_response.json()["sessions"]

    assert len(mobile_sessions) == 2

    current_mobile = [item for item in mobile_sessions if item["is_current"]]

    assert len(current_mobile) == 1
    assert current_mobile[0]["session_type"] == "mobile"


def test_sessions_list_excludes_revoked_and_expired_sessions(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    revoked = service.create(
        user_id=current_session.user_id,
        session_type=AuthSessionType.WEB,
    )

    expired = service.create(
        user_id=current_session.user_id,
        session_type=AuthSessionType.MOBILE,
    )

    service.revoke(session_id=revoked.session.id)

    expired.session.expires_at = datetime.now(UTC) - timedelta(days=1)

    session.commit()

    response = client.get(SESSIONS_URL)

    assert response.status_code == 200

    sessions = response.json()["sessions"]

    assert len(sessions) == 1
    assert sessions[0]["id"] == str(current_session.id)


def test_sessions_list_does_not_expose_other_users_sessions(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    other_user = User(
        username="anotheruser",
        password_hash=hash_password(TEST_PASSWORD),
    )

    session.add(other_user)
    session.commit()

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    other_session = service.create(
        user_id=other_user.id,
        session_type=AuthSessionType.WEB,
    )

    response = client.get(SESSIONS_URL)

    assert response.status_code == 200

    session_ids = {item["id"] for item in response.json()["sessions"]}

    assert str(current_session.id) in session_ids
    assert str(other_session.session.id) not in session_ids


def test_revoke_other_session_succeeds(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    other = service.create(
        user_id=current_session.user_id,
        session_type=AuthSessionType.WEB,
    )

    response = client.delete(
        f"{SESSIONS_URL}/{other.session.id}",
        headers=VALID_CSRF_HEADERS,
    )

    assert response.status_code == 204

    session.expire_all()

    revoked = session.get(AuthSession, other.session.id)
    current = session.get(AuthSession, current_session.id)

    assert revoked is not None
    assert revoked.revoked_at is not None

    assert current is not None
    assert current.revoked_at is None


def test_cannot_revoke_current_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    response = client.delete(
        f"{SESSIONS_URL}/{current_session.id}",
        headers=VALID_CSRF_HEADERS,
    )

    assert response.status_code == 409

    session.expire_all()

    current = session.get(AuthSession, current_session.id)

    assert current is not None
    assert current.revoked_at is None

    assert client.get(SESSIONS_URL).status_code == 200


def test_cannot_revoke_another_users_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    login_web_session(client)

    other_user = User(
        username="anotheruser",
        password_hash=hash_password(TEST_PASSWORD),
    )

    session.add(other_user)
    session.commit()

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    other = service.create(
        user_id=other_user.id,
        session_type=AuthSessionType.WEB,
    )

    response = client.delete(
        f"{SESSIONS_URL}/{other.session.id}",
        headers=VALID_CSRF_HEADERS,
    )

    assert response.status_code == 404

    session.expire_all()

    stored = session.get(AuthSession, other.session.id)

    assert stored is not None
    assert stored.revoked_at is None


def test_revoke_unknown_session_returns_404(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_web_session(client)

    response = client.delete(
        f"{SESSIONS_URL}/{uuid4()}",
        headers=VALID_CSRF_HEADERS,
    )

    assert response.status_code == 404


def test_revoke_all_other_sessions_preserves_current_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    web_other = service.create(
        user_id=current_session.user_id,
        session_type=AuthSessionType.WEB,
    )

    mobile_other = service.create(
        user_id=current_session.user_id,
        session_type=AuthSessionType.MOBILE,
    )

    response = client.delete(
        f"{SESSIONS_URL}/others",
        headers=VALID_CSRF_HEADERS,
    )

    assert response.status_code == 204

    session.expire_all()

    current = session.get(AuthSession, current_session.id)
    web = session.get(AuthSession, web_other.session.id)
    mobile = session.get(AuthSession, mobile_other.session.id)

    assert current is not None
    assert current.revoked_at is None

    assert web is not None
    assert web.revoked_at is not None

    assert mobile is not None
    assert mobile.revoked_at is not None


def test_revoke_all_other_sessions_is_idempotent(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_web_session(client)

    first = client.delete(
        f"{SESSIONS_URL}/others",
        headers=VALID_CSRF_HEADERS,
    )

    second = client.delete(
        f"{SESSIONS_URL}/others",
        headers=VALID_CSRF_HEADERS,
    )

    assert first.status_code == 204
    assert second.status_code == 204


def test_mobile_can_revoke_other_session(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    web_credential = login_web_session(client)
    web_session = resolve_web_session(session, web_credential)

    mobile_headers = mobile_login_headers(client)

    response = client.delete(
        f"{SESSIONS_URL}/{web_session.id}",
        headers={
            **mobile_headers,
            **VALID_CSRF_HEADERS,
        },
    )

    assert response.status_code == 204

    session.expire_all()

    stored = session.get(AuthSession, web_session.id)

    assert stored is not None
    assert stored.revoked_at is not None

    # The Mobile session remains authenticated.
    current = client.get(
        SESSIONS_URL,
        headers=mobile_headers,
    )

    assert current.status_code == 200

    assert any(
        item["is_current"] and item["session_type"] == "mobile"
        for item in current.json()["sessions"]
    )


def test_revoked_mobile_session_cannot_use_existing_access_token(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    web_credential = login_web_session(client)
    current_web = resolve_web_session(session, web_credential)

    mobile_headers = mobile_login_headers(client)

    sessions_response = client.get(
        SESSIONS_URL,
        headers=mobile_headers,
    )

    assert sessions_response.status_code == 200

    mobile_session = next(
        item for item in sessions_response.json()["sessions"] if item["is_current"]
    )

    assert mobile_session["session_type"] == "mobile"

    response = client.delete(
        f"{SESSIONS_URL}/{mobile_session['id']}",
        headers=VALID_CSRF_HEADERS,
    )

    assert response.status_code == 204

    # An existing access token must stop working after revocation.
    rejected = client.get(
        SESSIONS_URL,
        headers=mobile_headers,
    )

    assert rejected.status_code == 401

    # The Web session which performed the revocation remains active.
    web_response = client.get(SESSIONS_URL)

    assert web_response.status_code == 200
    assert web_response.json()["sessions"][0]["id"] == str(current_web.id)


def test_web_session_revocation_requires_valid_origin(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, session = auth_client

    credential = login_web_session(client)
    current_session = resolve_web_session(session, credential)

    service = AuthSessionService(
        session=session,
        repository=AuthSessionRepository(session),
        idle_expire_days=30,
    )

    other = service.create(
        user_id=current_session.user_id,
        session_type=AuthSessionType.WEB,
    )

    response = client.delete(
        f"{SESSIONS_URL}/{other.session.id}",
        headers={
            "Origin": "https://untrusted.example.com",
        },
    )

    assert response.status_code == 403

    session.expire_all()

    stored = session.get(AuthSession, other.session.id)

    assert stored is not None
    assert stored.revoked_at is None


def test_sessions_list_disables_caching(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    login_web_session(client)

    response = client.get(SESSIONS_URL)

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"


def test_mobile_sessions_list_disables_caching(
    auth_client: tuple[TestClient, Session],
) -> None:
    client, _ = auth_client

    headers = mobile_login_headers(client)

    response = client.get(
        SESSIONS_URL,
        headers=headers,
    )

    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"
