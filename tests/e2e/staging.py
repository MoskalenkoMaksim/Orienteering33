"""Run the active Windows release from the deployed Staging address."""

import argparse
import shutil
import sqlite3
from contextlib import closing
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import url2pathname

from ops.environment import EXECUTABLE, digest
from ops.probe import startup


def verify(address, release, expected_sha256, directory, godot=None):
    with closing(sqlite3.connect(f"{address}?mode=ro", uri=True)) as db:
        identity = db.execute("SELECT name FROM contour").fetchone()
        active = db.execute(
            "SELECT release, sha256 FROM deployments ORDER BY id DESC LIMIT 1"
        ).fetchone()
    if identity != ("staging",) or active != (release, expected_sha256):
        raise RuntimeError(f"Unexpected Staging release: {identity}, {active}")
    contour = Path(url2pathname(urlsplit(address).path)).parent
    directory.mkdir(parents=True, exist_ok=True)
    executable = directory / EXECUTABLE
    shutil.copyfile(contour / "releases" / release / EXECUTABLE, executable)
    if digest(executable) != expected_sha256:
        raise RuntimeError("The Staging executable does not match the build")
    details = startup(executable, directory, godot)
    expected = {"map": "map_01", "checkpoints": 8, "first_checkpoint": 1}
    if details != expected:
        raise RuntimeError(f"Unexpected route: {details}, expected {expected}")
    print(f"E2E passed: {address} release={release}, sha256={expected_sha256}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("address")
    parser.add_argument("release")
    parser.add_argument("sha256")
    parser.add_argument("directory", type=Path)
    parser.add_argument("--godot")
    arguments = parser.parse_args()
    verify(arguments.address, arguments.release, arguments.sha256, arguments.directory, arguments.godot)
