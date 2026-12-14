"""Verify that an Android APK or App Bundle carries the release notices."""

import gzip
import re
import sys
from pathlib import Path
from zipfile import ZipFile


if len(sys.argv) != 2:
    raise SystemExit("Usage: python tool/check_android_notices.py <apk-or-aab>")

artifact = Path(sys.argv[1])
root = Path(__file__).resolve().parents[1]
assets = ("base/" if artifact.suffix == ".aab" else "") + "assets/flutter_assets/"
notice_path = assets + "NOTICES.Z"
source_path = assets + "licenses/Linux-networking-sources.txt"
with ZipFile(artifact) as android:
    if missing := {notice_path, source_path} - set(android.namelist()):
        raise SystemExit(f"Missing packaged assets: {', '.join(sorted(missing))}")
    notices = gzip.decompress(android.read(notice_path)).decode("utf-8")
    sources = android.read(source_path)

required = {"dbus", "nm", "rct_monitor", "flutter", "workmanager_android"}
packages = {
    package
    for section in notices.split("\n" + "-" * 80 + "\n")
    for package in section.split("\n\n", 1)[0].splitlines()
}
if missing := required - packages:
    raise SystemExit(f"Missing packaged notices: {', '.join(sorted(missing))}")

expected_sources = root / "licenses/Linux-networking-sources.txt"
if sources.decode("utf-8").splitlines() != expected_sources.read_text(
    encoding="utf-8"
).splitlines():
    raise SystemExit("Packaged Linux source notices differ from the repository")

lockfile = (root / "pubspec.lock").read_text(encoding="utf-8")
for package in ("dbus", "nm"):
    match = re.search(
        rf'^  {package}:\n(?:    [^\n]*\n)*?    version: "?([^"\s]+)',
        lockfile,
        re.MULTILINE,
    )
    if not match:
        raise SystemExit(f"Could not find the locked version of {package}")
    url = f"https://pub.dev/api/archives/{package}-{match[1]}.tar.gz"
    if url.encode("utf-8") not in sources:
        raise SystemExit(f"Missing source URL for the locked version of {package}")

print(f"Verified bundled licenses and Linux source notices in {artifact.name}")
