from __future__ import annotations

import os

os.environ["DATABASE_URL"] = "sqlite:///./test_google_auth.db"
os.environ["LLM_PROVIDER"] = "none"
os.environ["FIREBASE_PROJECT_ID"] = "smart-study-test-project"
os.environ["GOOGLE_CLIENT_ID"] = "test-google-client-id.apps.googleusercontent.com"

import pytest
from fastapi import HTTPException, status
from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.core.database import Base, engine
from app.main import app
from app.services.auth import auth_service as auth_service_module
from app.services.auth.google_verifier import GoogleUserInfo


@pytest.fixture()
def client():
    get_settings.cache_clear()
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    with TestClient(app) as c:
        yield c


def test_firebase_google_login_creates_new_user_and_returns_tokens(
    client: TestClient, monkeypatch
):
    def fake_verify(
        id_token: str,
        allowed_client_ids: list[str],
        firebase_project_id: str = "",
    ) -> GoogleUserInfo:
        assert id_token == "valid-firebase-id-token-123"
        assert firebase_project_id == "smart-study-test-project"
        return GoogleUserInfo(
            email="newgoogle@example.com",
            full_name="Google Student",
            sub="firebase-sub-1",
        )

    monkeypatch.setattr(auth_service_module, "verify_google_id_token", fake_verify)

    resp = client.post(
        "/api/v1/auth/google",
        json={"id_token": "valid-firebase-id-token-123"},
    )
    assert resp.status_code == 200
    tokens = resp.json()
    assert tokens["token_type"] == "bearer"

    me = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {tokens['access_token']}"},
    )
    assert me.status_code == 200
    assert me.json()["email"] == "newgoogle@example.com"
    assert me.json()["full_name"] == "Google Student"


def test_google_login_existing_email_reuses_account(client: TestClient, monkeypatch):
    reg = client.post(
        "/api/v1/auth/register",
        json={
            "email": "existing@example.com",
            "full_name": "Existing User",
            "password": "password123",
        },
    )
    assert reg.status_code == 201
    existing_id = reg.json()["id"]

    def fake_verify(
        id_token: str,
        allowed_client_ids: list[str],
        firebase_project_id: str = "",
    ) -> GoogleUserInfo:
        return GoogleUserInfo(
            email="existing@example.com",
            full_name="Existing User Google",
            sub="firebase-sub-2",
        )

    monkeypatch.setattr(auth_service_module, "verify_google_id_token", fake_verify)

    resp = client.post(
        "/api/v1/auth/google",
        json={"id_token": "valid-firebase-id-token-456"},
    )
    assert resp.status_code == 200
    access_token = resp.json()["access_token"]

    me = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {access_token}"},
    )
    assert me.status_code == 200
    assert me.json()["id"] == existing_id


def test_google_login_invalid_token_returns_401(client: TestClient, monkeypatch):
    def fake_verify(
        id_token: str,
        allowed_client_ids: list[str],
        firebase_project_id: str = "",
    ) -> GoogleUserInfo:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase token",
        )

    monkeypatch.setattr(auth_service_module, "verify_google_id_token", fake_verify)

    resp = client.post(
        "/api/v1/auth/google",
        json={"id_token": "invalid-firebase-id-token"},
    )
    assert resp.status_code == 401


def test_google_login_unconfigured_returns_503(client: TestClient, monkeypatch):
    monkeypatch.setenv("FIREBASE_PROJECT_ID", "")
    monkeypatch.setenv("GOOGLE_CLIENT_ID", "")
    get_settings.cache_clear()
    try:
        resp = client.post(
            "/api/v1/auth/google",
            json={"id_token": "any-firebase-id-token-123"},
        )
        assert resp.status_code == 503
    finally:
        monkeypatch.setenv("FIREBASE_PROJECT_ID", "smart-study-test-project")
        monkeypatch.setenv(
            "GOOGLE_CLIENT_ID",
            "test-google-client-id.apps.googleusercontent.com",
        )
        get_settings.cache_clear()
