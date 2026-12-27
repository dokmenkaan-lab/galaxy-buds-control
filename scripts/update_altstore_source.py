#!/usr/bin/env python3
"""Updates altstore-source.json with exact IPA file size, release URL, and ISO-8601 timestamp."""

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, help="Path to altstore-source.json")
    parser.add_argument("--ipa", required=True, help="Path to built GalaxyBudsControl.ipa")
    parser.add_argument("--version", default="1.0")
    parser.add_argument("--build-version", default="1")
    parser.add_argument("--download-url", required=True)
    args = parser.parse_args()

    source_path = Path(args.source)
    ipa_path = Path(args.ipa)

    if not ipa_path.is_file():
        raise SystemExit(f"IPA not found: {ipa_path}")

    size_bytes = ipa_path.stat().st_size
    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    data = json.loads(source_path.read_text(encoding="utf-8"))
    app = data["apps"][0]
    latest = app["versions"][0]
    latest["version"] = args.version
    latest["buildVersion"] = args.build_version
    latest["date"] = now_iso
    latest["downloadURL"] = args.download_url
    latest["size"] = size_bytes

    if data.get("news"):
        data["news"][0]["date"] = now_iso

    source_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Updated {source_path} -> size={size_bytes} bytes, date={now_iso}")


if __name__ == "__main__":
    main()
