#!/usr/bin/env python3
"""Update AltStore / SideStore source.json with a newly released IPA."""

from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

SCHEMA_URL = "https://github.com/SideStore/sidestore-source-types/raw/main/schema.json"
MAX_VERSIONS = 15


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def build_default_source(repo: str, branch: str) -> dict:
    raw_base = f"https://raw.githubusercontent.com/{repo}/{branch}"
    return {
        "$schema": SCHEMA_URL,
        "name": "郑大助手（ZzuCampus）官方源",
        "identifier": "edu.zzu.campushelper.source",
        "subtitle": "郑大助手原生 SwiftUI iOS 版自动更新源",
        "description": "每次代码提交后由 GitHub Actions 自动构建并发布，支持 SideStore / AltStore 一键更新。",
        "iconURL": f"{raw_base}/ZzuCampus/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
        "website": f"https://github.com/{repo}",
        "tintColor": "#C41E3A",
        "featuredApps": ["edu.zzu.campushelper"],
        "apps": [
            {
                "name": "郑大助手",
                "bundleIdentifier": "edu.zzu.campushelper",
                "developerName": "ZzuCampus",
                "subtitle": "郑州大学校园助手原生 iOS 版",
                "localizedDescription": (
                    "原生 SwiftUI 打造的郑州大学校园助手：周课表管理、内置教务直抓、"
                    "DDL 倒计时墙、GPA 绩点测算、四校区干饭转盘，100% 本地存储、无广告。"
                ),
                "iconURL": f"{raw_base}/ZzuCampus/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
                "tintColor": "#C41E3A",
                "category": "utilities",
                "versions": [],
                "appPermissions": {
                    "entitlements": [],
                    "privacy": {},
                },
            }
        ],
        "news": [],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Update SideStore/AltStore source.json")
    parser.add_argument("--source", required=True, help="Path to source.json")
    parser.add_argument("--repo", required=True, help="GitHub repo owner/name")
    parser.add_argument("--branch", default="main", help="Default branch name")
    parser.add_argument("--version", required=True, help="CFBundleShortVersionString (e.g. 2.1.0)")
    parser.add_argument("--build-version", required=True, help="CFBundleVersion (e.g. 211)")
    parser.add_argument("--min-os", default="16.0", help="Minimum iOS version")
    parser.add_argument("--ipa", required=True, help="Path to the built .ipa file")
    parser.add_argument("--download-url", required=True, help="Direct HTTPS download URL for the .ipa")
    parser.add_argument("--notes", default="", help="Release notes / commit summary")
    args = parser.parse_args()

    source_path = Path(args.source)
    ipa_path = Path(args.ipa)
    if not ipa_path.is_file():
        raise FileNotFoundError(f"IPA not found: {ipa_path}")

    if source_path.is_file():
        data = json.loads(source_path.read_text(encoding="utf-8"))
    else:
        data = build_default_source(args.repo, args.branch)

    raw_base = f"https://raw.githubusercontent.com/{args.repo}/{args.branch}"
    icon_url = f"{raw_base}/ZzuCampus/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    data["$schema"] = SCHEMA_URL
    data["iconURL"] = icon_url
    data["website"] = f"https://github.com/{args.repo}"

    apps = data.setdefault("apps", [])
    app = next((a for a in apps if a.get("bundleIdentifier") == "edu.zzu.campushelper"), None)
    if app is None:
        app = build_default_source(args.repo, args.branch)["apps"][0]
        apps.insert(0, app)

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    ipa_size = ipa_path.stat().st_size
    ipa_sha256 = sha256_file(ipa_path)
    notes = (args.notes or "").strip() or f"自动构建版本 v{args.version} (Build {args.build_version})"

    new_entry = {
        "version": args.version,
        "buildVersion": str(args.build_version),
        "date": now_iso,
        "localizedDescription": notes,
        "downloadURL": args.download_url,
        "size": ipa_size,
        "minOSVersion": args.min_os,
        "sha256": ipa_sha256,
    }

    existing_versions = [
        v
        for v in app.get("versions", [])
        if not (
            str(v.get("version")) == str(args.version)
            and str(v.get("buildVersion")) == str(args.build_version)
        )
    ]
    app["versions"] = [new_entry, *existing_versions][:MAX_VERSIONS]

    # Top-level fields for legacy AltStore / strict SideStore compatibility
    app["iconURL"] = icon_url
    app["version"] = args.version
    app["versionDate"] = now_iso
    app["versionDescription"] = notes
    app["downloadURL"] = args.download_url
    app["size"] = ipa_size

    source_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {source_path} with v{args.version} (build {args.build_version}), size={ipa_size} bytes")


if __name__ == "__main__":
    main()
