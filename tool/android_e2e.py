"""Run the live monitoring test twice on a clean Android emulator."""

import argparse
from pathlib import Path
import re
import shutil
import socket
import subprocess
import time

from e2e_process import process


ROOT = Path(__file__).resolve().parents[1]
APP_ID = "de.rctmonitor.rct_monitor"
TEST = "integration_test/live_monitor_test.dart"
SIMULATOR = (
    "rctclient[cli] @ git+https://github.com/svalouch/python-rctclient.git"
    "@636aabf077998f2e79f120acba3fcca160ff2026"
)
SIMULATOR_ADDRESS = ("127.0.0.1", 8899)


def wait_for_simulator(simulator):
    deadline = time.monotonic() + 60
    while simulator.poll() is None and time.monotonic() < deadline:
        try:
            with socket.create_connection(SIMULATOR_ADDRESS, timeout=1):
                return
        except OSError:
            time.sleep(0.2)
    raise RuntimeError("The RCT reference simulator did not start on TCP port 8899.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("device", help="ID of a clean emulator, e.g. emulator-5554")
    args = parser.parse_args()
    if not re.fullmatch(r"emulator-[0-9]+", args.device):
        parser.error("Select an Android emulator for the integration test.")

    adb = ["adb", "-s", args.device]

    def app_installed():
        result = subprocess.run(
            [*adb, "shell", "pm", "list", "packages", APP_ID],
            check=True,
            capture_output=True,
            text=True,
            timeout=15,
        )
        return f"package:{APP_ID}" in result.stdout.splitlines()

    if app_installed():
        parser.error("RCT Monitor is already installed. Use a disposable emulator.")

    with socket.socket() as port_check:
        port_check.bind(SIMULATOR_ADDRESS)

    with process(
        [
            "uvx",
            "--from",
            SIMULATOR,
            "rctclient",
            "simulator",
            "--host",
            SIMULATOR_ADDRESS[0],
            "--port",
            str(SIMULATOR_ADDRESS[1]),
        ],
        cwd=ROOT,
    ) as simulator:
        try:
            wait_for_simulator(simulator)
            def run_phase(*options):
                command = [shutil.which("flutter") or "flutter", "test", "-d",
                           args.device, "--no-uninstall", *options, TEST]
                with process(command, cwd=ROOT) as flutter:
                    if flutter.wait(timeout=900):
                        raise subprocess.CalledProcessError(flutter.returncode, command)

            run_phase()
            subprocess.run(
                [*adb, "shell", "am", "force-stop", APP_ID], check=True, timeout=15
            )
            run_phase("--dart-define=RCT_RESTORE_SETUP=true")
        finally:
            subprocess.run([*adb, "wait-for-device"], check=True, timeout=30)
            if app_installed():
                subprocess.run([*adb, "uninstall", APP_ID], check=True, timeout=30)


if __name__ == "__main__":
    main()
