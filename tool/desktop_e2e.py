"""Verify that the desktop release reads EMMA, archives data and reconnects."""

import argparse
from contextlib import closing, contextmanager
from ipaddress import ip_address, ip_network
import json
import os
from pathlib import Path
import socket
import sqlite3
import subprocess
from tempfile import TemporaryDirectory
from time import monotonic, sleep

from e2e_process import process


ROOT = Path(__file__).resolve().parents[1]
SERIAL = "SITE-TEST"
WINDOWS = os.name == "nt"


def local_address():
    if WINDOWS:
        addresses = socket.gethostbyname_ex(socket.gethostname())[2]
    else:
        interfaces = json.loads(
            subprocess.check_output(["ip", "-j", "-4", "addr", "show", "scope", "global"])
        )
        addresses = [entry["local"] for interface in interfaces for entry in interface["addr_info"]]
    private_networks = [ip_network(network) for network in
                        ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]
    for address in addresses:
        if any(ip_address(address) in network for network in private_networks):
            return address
    raise SystemExit("The fixture requires a private IPv4 address on this computer.")


def wait_for_reading(app, database, after=0):
    deadline = monotonic() + 15
    while monotonic() < deadline:
        if app.poll() is not None:
            raise RuntimeError(f"Solaranlage exited with code {app.returncode}")
        if database.exists():
            with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
                # The file can appear before the app commits its initial schema.
                if db.execute("SELECT 1 FROM sqlite_master WHERE name = 'samples'").fetchone():
                    row = db.execute(
                        "SELECT observed_ms, reading FROM samples "
                        "WHERE serial = ? AND observed_ms > ? ORDER BY observed_ms DESC LIMIT 1",
                        (SERIAL, after),
                    ).fetchone()
                    if row:
                        return row[0], json.loads(row[1])
        sleep(0.1)
    raise TimeoutError("The app did not archive a new EMMA reading.")


@contextmanager
def test_profile(data):
    # Windows resolves RoamingAppData via Win32, ignoring XDG_DATA_HOME.
    support = (Path(os.environ["APPDATA"]) / "de.rctmonitor" / "Solaranlage"
               if WINDOWS else data / "de.rctmonitor.rct_monitor")
    support.mkdir(parents=True, exist_ok=False)
    try:
        yield support
    finally:
        if WINDOWS:
            for name in ("shared_preferences.json", "rct-monitor.sqlite",
                         "rct-monitor.sqlite-shm", "rct-monitor.sqlite-wal",
                         "rct-monitor.sqlite-journal"):
                (support / name).unlink(missing_ok=True)
            support.rmdir()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dart", default="dart.bat" if WINDOWS else "dart")
    parser.add_argument("--app", type=Path,
                        default=ROOT / ("build/windows/x64/runner/Release/Solaranlage.exe"
                                        if WINDOWS else "build/linux/x64/release/bundle/solaranlage"))
    args = parser.parse_args()
    app = args.app.resolve()
    address = local_address()

    # A release can start without wiring the desktop database or network layer.
    # Require the expected values on disk and a fresh sample after restart.
    with (TemporaryDirectory(prefix="solaranlage-e2e-") as directory,
          test_profile(Path(directory) / "data") as support):
        data = Path(directory) / "data"
        database = support / "rct-monitor.sqlite"
        env = dict(os.environ, XDG_DATA_HOME=str(data),
                   XDG_CONFIG_HOME=f"{directory}/config",
                   XDG_CACHE_HOME=f"{directory}/cache")
        log_path = Path(directory) / "app.log"
        ready = Path(directory) / "port"
        with process([args.dart, ROOT / "tool/emma_test_server.dart", address, ready],
                     cwd=ROOT) as server:
            deadline = monotonic() + 45
            while not ready.exists() or not ready.stat().st_size:
                if server.poll() is not None or monotonic() >= deadline:
                    raise RuntimeError("The EMMA fixture did not start.")
                sleep(0.1)
            port = int(ready.read_text())
            profile = {"address": address, "serial": SERIAL, "manufacturer": "huawei",
                       "port": port, "unitId": 0, "huaweiMode": "emma"}
            (support / "shared_preferences.json").write_text(json.dumps({
                "flutter.inverterProfilesV2": json.dumps({"active": SERIAL, "profiles": [profile]}),
            }), encoding="utf-8")
            try:
                observed = 0
                with log_path.open("w", encoding="utf-8") as log:
                    for phase in ("first start", "restart"):
                        with process([str(app)], env=env, stdout=log,
                                     stderr=subprocess.STDOUT) as running:
                            # A late write from the first process cannot satisfy restart.
                            observed, reading = wait_for_reading(running, database, observed)
                            details = reading["details"]
                            actual = (reading["solar"], reading["home"], reading["grid"],
                                      reading["charge"], details["emmaInverter2AcWatts"],
                                      details["emmaInverter3AcWatts"], details["wallboxWatts"])
                            if actual != (1200, 3400, 2000, 0.7, 600, 800, 11000):
                                raise AssertionError(f"Unexpected {phase} reading: {actual}")
                            print(f"Passed {phase}: archived EMMA, both inverters and wallbox")
                        with closing(sqlite3.connect(database)) as db:
                            observed = db.execute("SELECT MAX(observed_ms) FROM samples").fetchone()[0]
            except Exception:
                print(log_path.read_text(encoding="utf-8"))
                raise


if __name__ == "__main__":
    main()
