#!/usr/bin/env python3
"""Build separate upload archives for the ws-lyrics KDE Store products."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parent
LICENSE_PATH = ROOT / "LICENSE"
PRODUCTS = (
    ("widget", "Plasma/Applet", "ws-lyrics-widget", ".plasmoid"),
    ("lockscreen", "Plasma/Wallpaper", "ws-lyrics-lockscreen", ".zip"),
)
EXCLUDED_SUFFIXES = {".pyc", ".pyo"}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=ROOT / "dist" / "kde-store",
        help="directory for the upload archives (default: dist/kde-store)",
    )
    args = parser.parse_args()
    output_dir = args.output_dir.resolve()
    output_dir.mkdir(parents=True, exist_ok=True)
    if not LICENSE_PATH.is_file():
        raise SystemExit(f"Missing license file: {LICENSE_PATH}")

    product_ids: set[str] = set()
    for folder, expected_structure, archive_name, extension in PRODUCTS:
        package_dir = ROOT / folder / "package"
        metadata_path = package_dir / "metadata.json"
        if not metadata_path.is_file():
            raise SystemExit(f"Missing package metadata: {metadata_path}")

        try:
            metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            raise SystemExit(f"Invalid package metadata at {metadata_path}: {error}") from error

        plugin = metadata.get("KPlugin", {})
        product_id = plugin.get("Id")
        version = plugin.get("Version")
        if metadata.get("KPackageStructure") != expected_structure:
            raise SystemExit(f"{metadata_path} must declare KPackageStructure {expected_structure}")
        if not product_id or not version:
            raise SystemExit(f"{metadata_path} must declare KPlugin.Id and KPlugin.Version")
        if product_id in product_ids:
            raise SystemExit(f"Duplicate KDE Store product ID: {product_id}")
        product_ids.add(product_id)

        archive_path = output_dir / f"{archive_name}-{version}{extension}"
        with ZipFile(archive_path, "w", compression=ZIP_DEFLATED) as archive:
            archive.write(LICENSE_PATH, "LICENSE")
            for path in sorted(package_dir.rglob("*")):
                relative_path = path.relative_to(package_dir)
                if not path.is_file():
                    continue
                if "__pycache__" in relative_path.parts or path.suffix in EXCLUDED_SUFFIXES:
                    continue
                archive.write(path, relative_path.as_posix())

        with ZipFile(archive_path) as archive:
            if "metadata.json" not in archive.namelist():
                raise SystemExit(f"Archive does not have metadata.json at its root: {archive_path}")
        print(f"Created {archive_path}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
