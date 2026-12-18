"""Stop the app or simulator even when a test assertion fails."""

from contextlib import contextmanager
import os
import subprocess


@contextmanager
def process(command, **kwargs):
    with subprocess.Popen(command, **kwargs) as child:
        try:
            yield child
        finally:
            if child.poll() is None:
                # Windows launchers for uvx and Dart spawn child processes.
                if os.name == "nt":
                    subprocess.run(["taskkill", "/PID", str(child.pid), "/T", "/F"],
                                   timeout=15, check=False, stdout=subprocess.DEVNULL)
                else:
                    child.terminate()
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
