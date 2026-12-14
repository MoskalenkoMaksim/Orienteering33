"""Prepare and keep one local Windows Staging game running for an external E2E client."""

import argparse
import os
import subprocess
from contextlib import contextmanager
from pathlib import Path

from tests.e2e.staging import active_executable, read_json, write_json


@contextmanager
def running_game(address, release, sha256, directory, engine, script=None):
    executable = active_executable(address, release, sha256)
    script = script or Path(__file__).with_name("gameplay.gd")
    directory = directory.resolve()
    directory.mkdir(parents=True)
    profile = directory / "profile"
    profile.mkdir()
    engine_path = Path(engine)
    if engine_path.name.lower().endswith("_console.exe"):
        # Windows ships a console launcher that spawns a second process.
        engine = engine_path.with_name(engine_path.name[:-len("_console.exe")] + ".exe")
    args = [
        engine, "--headless", "--max-fps", "120", "--main-pack", executable,
        "--log-file", directory / "staging.log",
        "--script", script.resolve(), "--", directory,
    ]
    with (directory / "launcher.log").open("wb") as stream:
        process = subprocess.Popen(
            args, cwd=profile, stdout=stream, stderr=subprocess.STDOUT,
            env=dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile)),
        )
        try:
            ready = read_json(directory / "ready.json", timeout=30, process=process)
            if ready["pid"] != process.pid:
                raise RuntimeError("Readiness marker came from another game process")
            write_json(directory / "session.json", {
                "pid": process.pid, "address": address, "release": release, "sha256": sha256,
            })
            yield process
        finally:
            if process.poll() is None:
                process.terminate()
            process.wait(timeout=10)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("address")
    parser.add_argument("release")
    parser.add_argument("sha256")
    parser.add_argument("directory", type=Path)
    parser.add_argument("--engine", default="godot")
    arguments = parser.parse_args()
    with running_game(
        arguments.address, arguments.release, arguments.sha256, arguments.directory, arguments.engine,
    ) as running:
        print(f"Staging game ready: PID {running.pid}, session {arguments.directory}", flush=True)
        try:
            raise SystemExit(running.wait())
        except KeyboardInterrupt:
            pass
