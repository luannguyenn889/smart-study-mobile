import re
import time
from dataclasses import dataclass

import httpx
from fastapi import HTTPException, status
from jose import JWTError, jwt

GOOGLE_TOKENINFO_URL = "https://oauth2.googleapis.com/tokeninfo"
FIREBASE_CERTS_URL = (
    "https://www.googleapis.com/robot/v1/metadata/x509/"
    "securetoken@system.gserviceaccount.com"
)
ALLOWED_GOOGLE_ISSUERS = {"accounts.google.com", "https://accounts.google.com"}

_MAX_AGE_RE = re.compile(r"max-age=(\d+)")
_cached_firebase_certs: dict[str, str] = {}
_cached_firebase_certs_expiry: float = 0.0


@dataclass(frozen=True)
class GoogleUserInfo:
    email: str
    full_name: str
    sub: str


def _extract_user_info(payload: dict) -> GoogleUserInfo:
    email_verified = payload.get("email_verified")
    if email_verified not in (True, "true"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Google account email is not verified",
        )

    email = payload.get("email")
    if not isinstance(email, str) or not email.strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token does not contain a valid email",
        )
    normalized_email = email.strip().lower()

    raw_name = payload.get("name")
    if isinstance(raw_name, str) and len(raw_name.strip()) >= 2:
        full_name = raw_name.strip()
    else:
        prefix = normalized_email.split("@", maxsplit=1)[0].strip()
        full_name = prefix if len(prefix) >= 2 else "Google User"

    sub = str(payload.get("sub") or payload.get("user_id") or "")
    return GoogleUserInfo(email=normalized_email, full_name=full_name, sub=sub)


def _get_firebase_certs(
    *,
    force_refresh: bool = False,
    timeout_seconds: float = 10.0,
) -> dict[str, str]:
    global _cached_firebase_certs, _cached_firebase_certs_expiry

    now = time.monotonic()
    if (
        not force_refresh
        and _cached_firebase_certs
        and now < _cached_firebase_certs_expiry
    ):
        return _cached_firebase_certs

    try:
        response = httpx.get(FIREBASE_CERTS_URL, timeout=timeout_seconds)
    except httpx.HTTPError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Unable to fetch Firebase public certificates",
        ) from exc

    if response.status_code != status.HTTP_200_OK:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Unable to fetch Firebase public certificates",
        )

    try:
        certs = response.json()
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Invalid Firebase certificates response",
        ) from exc

    if not isinstance(certs, dict) or not certs:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Empty Firebase certificates response",
        )

    cache_control = response.headers.get("cache-control", "")
    match = _MAX_AGE_RE.search(cache_control)
    max_age = int(match.group(1)) if match else 3600

    _cached_firebase_certs = {str(k): str(v) for k, v in certs.items()}
    _cached_firebase_certs_expiry = now + max(60, max_age)
    return _cached_firebase_certs


def verify_firebase_id_token(
    id_token: str,
    project_id: str,
    timeout_seconds: float = 10.0,
) -> GoogleUserInfo:
    """Verify a Firebase Auth ID token using Google's public X.509 certs."""
    clean_project_id = project_id.strip()
    if not clean_project_id:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Firebase Auth is not configured on the server",
        )

    try:
        header = jwt.get_unverified_header(id_token)
    except JWTError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Malformed Firebase token header",
        ) from exc

    if header.get("alg") != "RS256" or not header.get("kid"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Unsupported Firebase token algorithm or missing key ID",
        )

    kid = str(header["kid"])
    certs = _get_firebase_certs(timeout_seconds=timeout_seconds)
    cert = certs.get(kid)
    if cert is None:
        certs = _get_firebase_certs(
            force_refresh=True,
            timeout_seconds=timeout_seconds,
        )
        cert = certs.get(kid)

    if cert is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Unknown Firebase token signing key",
        )

    expected_issuer = f"https://securetoken.google.com/{clean_project_id}"
    try:
        payload = jwt.decode(
            id_token,
            cert,
            algorithms=["RS256"],
            audience=clean_project_id,
            issuer=expected_issuer,
        )
    except JWTError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase token",
        ) from exc

    sub = payload.get("sub")
    if not isinstance(sub, str) or not sub.strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firebase token is missing subject claim",
        )

    return _extract_user_info(payload)


def verify_google_id_token(
    id_token: str,
    allowed_client_ids: list[str],
    firebase_project_id: str = "",
    timeout_seconds: float = 10.0,
) -> GoogleUserInfo:
    """Verify a Firebase ID token (preferred) or raw Google ID token."""
    if firebase_project_id.strip():
        return verify_firebase_id_token(
            id_token=id_token,
            project_id=firebase_project_id,
            timeout_seconds=timeout_seconds,
        )

    if not allowed_client_ids:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Google/Firebase Sign-In is not configured on the server",
        )

    try:
        response = httpx.get(
            GOOGLE_TOKENINFO_URL,
            params={"id_token": id_token},
            timeout=timeout_seconds,
        )
    except httpx.HTTPError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Unable to verify Google token right now",
        ) from exc

    if response.status_code != status.HTTP_200_OK:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Google token",
        )

    try:
        payload = response.json()
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid Google token payload",
        ) from exc

    if payload.get("aud") not in allowed_client_ids:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Google token audience does not match allowed client IDs",
        )

    if payload.get("iss") not in ALLOWED_GOOGLE_ISSUERS:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid Google token issuer",
        )

    return _extract_user_info(payload)
