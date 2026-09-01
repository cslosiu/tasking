#!/usr/bin/env python3
"""Upload App Store Connect metadata from fastlane/metadata/en-US via the ASC API."""

from __future__ import annotations

import argparse
import json
import os
import ssl
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

try:
    import certifi
    import jwt
except ImportError as exc:  # pragma: no cover
    raise SystemExit(
        "Missing dependencies. Install with:\n"
        "  pip install -r scripts/requirements-appstore.txt"
    ) from exc

API_BASE = "https://api.appstoreconnect.apple.com"
DEFAULT_BUNDLE_ID = "com.losiu.tasking"
DEFAULT_LOCALE = "en-US"
METADATA_DIR = Path(__file__).resolve().parent.parent / "fastlane" / "metadata"


def read_metadata_file(path: Path) -> str:
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8").strip()


def load_metadata(locale: str = DEFAULT_LOCALE) -> dict[str, str]:
    locale_dir = METADATA_DIR / locale
    review_dir = METADATA_DIR / "review_information"
    return {
        "name": read_metadata_file(locale_dir / "name.txt"),
        "subtitle": read_metadata_file(locale_dir / "subtitle.txt"),
        "privacyPolicyUrl": read_metadata_file(locale_dir / "privacy_url.txt"),
        "description": read_metadata_file(locale_dir / "description.txt"),
        "keywords": read_metadata_file(locale_dir / "keywords.txt"),
        "promotionalText": read_metadata_file(locale_dir / "promotional_text.txt"),
        "whatsNew": read_metadata_file(locale_dir / "release_notes.txt"),
        "supportUrl": read_metadata_file(locale_dir / "support_url.txt"),
        "marketingUrl": read_metadata_file(locale_dir / "marketing_url.txt"),
        "reviewNotes": read_metadata_file(review_dir / "notes.txt"),
    }


class AppStoreConnectClient:
    def __init__(self, key_id: str, issuer_id: str, private_key: str) -> None:
        self.key_id = key_id
        self.issuer_id = issuer_id
        self.private_key = private_key

    def _token(self) -> str:
        now = int(time.time())
        headers = {"alg": "ES256", "kid": self.key_id, "typ": "JWT"}
        payload = {
            "iss": self.issuer_id,
            "iat": now,
            "exp": now + 1200,
            "aud": "appstoreconnect-v1",
        }
        return jwt.encode(payload, self.private_key, algorithm="ES256", headers=headers)

    def request(
        self,
        method: str,
        path: str,
        *,
        query: dict[str, str] | None = None,
        body: dict | None = None,
    ) -> dict:
        url = f"{API_BASE}{path}"
        if query:
            url = f"{url}?{urllib.parse.urlencode(query)}"

        data = None
        headers = {
            "Authorization": f"Bearer {self._token()}",
            "Accept": "application/json",
        }
        if body is not None:
            data = json.dumps(body).encode("utf-8")
            headers["Content-Type"] = "application/json"

        request = urllib.request.Request(url, data=data, headers=headers, method=method)
        context = ssl.create_default_context(cafile=certifi.where())
        try:
            with urllib.request.urlopen(request, context=context) as response:
                raw = response.read().decode("utf-8")
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"{method} {path} failed ({error.code}): {detail}") from error

    def get(self, path: str, query: dict[str, str] | None = None) -> dict:
        return self.request("GET", path, query=query)

    def patch(self, path: str, body: dict) -> dict:
        return self.request("PATCH", path, body=body)

    def post(self, path: str, body: dict) -> dict:
        return self.request("POST", path, body=body)


def first_data(payload: dict) -> dict:
    items = payload.get("data", [])
    if not items:
        raise RuntimeError("App Store Connect API returned no data.")
    return items[0]


def find_by_locale(items: list[dict], locale: str) -> dict | None:
    for item in items:
        if item.get("attributes", {}).get("locale") == locale:
            return item
    return None


def editable_states() -> set[str]:
    return {
        "PREPARE_FOR_SUBMISSION",
        "DEVELOPER_REJECTED",
        "REJECTED",
        "METADATA_REJECTED",
        "WAITING_FOR_REVIEW",
        "IN_REVIEW",
    }


def resolve_app_id(client: AppStoreConnectClient, bundle_id: str) -> str:
    payload = client.get("/v1/apps", query={"filter[bundleId]": bundle_id})
    return first_data(payload)["id"]


def resolve_app_info_id(client: AppStoreConnectClient, app_id: str) -> str:
    payload = client.get(f"/v1/apps/{app_id}/appInfos")
    infos = payload.get("data", [])
    for info in infos:
        state = info.get("attributes", {}).get("appStoreState")
        if state in (None, "PREPARE_FOR_SUBMISSION", "READY_FOR_SALE"):
            return info["id"]
    return first_data(payload)["id"]


def resolve_or_create_app_info_localization(
    client: AppStoreConnectClient,
    app_info_id: str,
    locale: str,
    metadata: dict[str, str],
) -> str:
    payload = client.get(f"/v1/appInfos/{app_info_id}/appInfoLocalizations")
    existing = find_by_locale(payload.get("data", []), locale)
    attributes = {
        "name": metadata["name"],
        "subtitle": metadata["subtitle"],
        "privacyPolicyUrl": metadata["privacyPolicyUrl"],
    }

    if existing:
        localization_id = existing["id"]
        client.patch(
            f"/v1/appInfoLocalizations/{localization_id}",
            {
                "data": {
                    "type": "appInfoLocalizations",
                    "id": localization_id,
                    "attributes": attributes,
                }
            },
        )
        return localization_id

    created = client.post(
        "/v1/appInfoLocalizations",
        {
            "data": {
                "type": "appInfoLocalizations",
                "attributes": {"locale": locale, **attributes},
                "relationships": {
                    "appInfo": {"data": {"type": "appInfos", "id": app_info_id}}
                },
            }
        },
    )
    return created["data"]["id"]


def resolve_version_id(client: AppStoreConnectClient, app_id: str) -> str:
    payload = client.get(
        f"/v1/apps/{app_id}/appStoreVersions",
        query={"filter[platform]": "IOS", "limit": "20"},
    )
    versions = payload.get("data", [])
    if not versions:
        raise RuntimeError(
            "No iOS App Store version found. Create version 1.0 in App Store Connect first."
        )

    for version in versions:
        state = version.get("attributes", {}).get("appStoreState", "")
        if state in editable_states():
            return version["id"]

    return versions[0]["id"]


def resolve_or_create_version_localization(
    client: AppStoreConnectClient,
    version_id: str,
    locale: str,
    metadata: dict[str, str],
) -> str:
    payload = client.get(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations")
    existing = find_by_locale(payload.get("data", []), locale)
    attributes = {
        "description": metadata["description"],
        "keywords": metadata["keywords"],
        "promotionalText": metadata["promotionalText"],
        "whatsNew": metadata["whatsNew"],
        "supportUrl": metadata["supportUrl"],
        "marketingUrl": metadata["marketingUrl"],
    }

    if existing:
        localization_id = existing["id"]
        client.patch(
            f"/v1/appStoreVersionLocalizations/{localization_id}",
            {
                "data": {
                    "type": "appStoreVersionLocalizations",
                    "id": localization_id,
                    "attributes": attributes,
                }
            },
        )
        return localization_id

    created = client.post(
        "/v1/appStoreVersionLocalizations",
        {
            "data": {
                "type": "appStoreVersionLocalizations",
                "attributes": {"locale": locale, **attributes},
                "relationships": {
                    "appStoreVersion": {
                        "data": {"type": "appStoreVersions", "id": version_id}
                    }
                },
            }
        },
    )
    return created["data"]["id"]


def update_review_notes(client: AppStoreConnectClient, version_id: str, notes: str) -> None:
    if not notes:
        return
    payload = client.get(f"/v1/appStoreVersions/{version_id}/appStoreReviewDetail")
    review_detail = first_data(payload)
    detail_id = review_detail["id"]
    client.patch(
        f"/v1/appStoreReviewDetails/{detail_id}",
        {
            "data": {
                "type": "appStoreReviewDetails",
                "id": detail_id,
                "attributes": {"notes": notes},
            }
        },
    )


def load_private_key(path: str | None) -> str:
    key_path = path or os.environ.get("APP_STORE_CONNECT_API_KEY_PATH")
    if not key_path:
        raise SystemExit(
            "Set APP_STORE_CONNECT_API_KEY_PATH to your AuthKey_XXXXXX.p8 file."
        )
    return Path(key_path).expanduser().read_text(encoding="utf-8")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundle-id", default=DEFAULT_BUNDLE_ID)
    parser.add_argument("--locale", default=DEFAULT_LOCALE)
    parser.add_argument("--key-id", default=os.environ.get("APP_STORE_CONNECT_API_KEY_ID"))
    parser.add_argument("--issuer-id", default=os.environ.get("APP_STORE_CONNECT_ISSUER_ID"))
    parser.add_argument("--key-path", default=os.environ.get("APP_STORE_CONNECT_API_KEY_PATH"))
    parser.add_argument("--dry-run", action="store_true", help="Print payload without uploading")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    metadata = load_metadata(args.locale)

    if args.dry_run:
        print(json.dumps(metadata, indent=2, ensure_ascii=False))
        return 0

    if not args.key_id or not args.issuer_id:
        raise SystemExit(
            "Set APP_STORE_CONNECT_API_KEY_ID and APP_STORE_CONNECT_ISSUER_ID."
        )

    private_key = load_private_key(args.key_path)
    client = AppStoreConnectClient(args.key_id, args.issuer_id, private_key)

    app_id = resolve_app_id(client, args.bundle_id)
    app_info_id = resolve_app_info_id(client, app_id)
    app_info_localization_id = resolve_or_create_app_info_localization(
        client, app_info_id, args.locale, metadata
    )
    version_id = resolve_version_id(client, app_id)
    version_localization_id = resolve_or_create_version_localization(
        client, version_id, args.locale, metadata
    )
    update_review_notes(client, version_id, metadata["reviewNotes"])

    print("Uploaded App Store metadata:")
    print(f"  app id: {app_id}")
    print(f"  app info localization: {app_info_localization_id}")
    print(f"  version id: {version_id}")
    print(f"  version localization: {version_localization_id}")
    print(f"  locale: {args.locale}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except RuntimeError as error:
        print(f"error: {error}", file=sys.stderr)
        raise SystemExit(1) from error
