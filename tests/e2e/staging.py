"""Run E2E checks against an already running local Staging game."""

import argparse
import json
import sqlite3
import time
from contextlib import closing, redirect_stdout
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import url2pathname

from ops.environment import EXECUTABLE, digest


def active_executable(address, release, sha256):
    with closing(sqlite3.connect(f"{address}?mode=ro", uri=True)) as db:
        identity = db.execute("SELECT name FROM contour").fetchone()
        active = db.execute(
            "SELECT release, sha256 FROM deployments ORDER BY id DESC LIMIT 1"
        ).fetchone()
    if identity != ("staging",) or active != (release, sha256):
        raise RuntimeError(f"Unexpected Staging release: {identity}, {active}")
    contour = Path(url2pathname(urlsplit(address).path)).parent
    executable = contour / "releases" / release / EXECUTABLE
    if digest(executable) != sha256:
        raise RuntimeError("The Staging executable does not match the deployed release")
    return executable


def read_json(path, timeout=15, process=None):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except (FileNotFoundError, PermissionError):
            # Windows may briefly lock a newly renamed response file.
            pass
        if process is not None and process.poll() is not None:
            raise RuntimeError(f"Staging exited before creating {path.name}: {process.returncode}")
        time.sleep(0.02)
    raise RuntimeError(f"Timed out waiting for {path}")


def write_json(path, data):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(data), encoding="utf-8")
    temporary.replace(path)


class Game:
    def __init__(self, directory, pid):
        self.directory = directory
        self.pid = pid
        self.sequence = 0

    def request(self, op="state", **parameters):
        self.sequence += 1
        write_json(
            self.directory / "request.json",
            {"id": self.sequence, "op": op, **parameters},
        )
        state = read_json(self.directory / f"reply-{self.sequence}.json")
        if state.get("pid") != self.pid:
            raise RuntimeError(f"Unexpected Staging response: {state}")
        return state

    def keys(self, *keys, ticks=2, settle=8):
        return self.request("input", keys=keys, ticks=ticks, settle=settle)


def check(condition, message):
    if not condition:
        raise AssertionError(message)
    print(message)


def maps_and_pause(game):
    state = game.request()
    check(state["hud"] and not state["menu"], "E2E-01: start from menu")
    check(not state["map_open"] and not state["hand_map"], "E2E-01: maps hidden at start")
    check(game.keys("M")["map_open"], "E2E-01: M opens screen map")
    check(not game.keys("M")["map_open"], "E2E-01: M closes screen map")
    check(game.keys("G", settle=30)["hand_map"], "E2E-01: G raises handheld map")
    check(not game.keys("G", settle=30)["hand_map"], "E2E-01: G lowers handheld map")
    paused = game.keys("Esc")
    check(paused["paused"], "E2E-01: Esc opens pause")
    held = game.keys("W", ticks=65)
    check(held["position"] == paused["position"], "E2E-01: paused input is ignored")
    check(held["elapsed"] == paused["elapsed"], "E2E-01: pause freezes HUD time")
    resumed = game.keys("Esc")
    check(not resumed["paused"], "E2E-01: Esc resumes the game")
    return resumed


def early_finish(game, state):
    finish_x, finish_z = state["finish"]
    for _ in range(120):
        if state["finished"]:
            break
        x, z = state["position"]
        directions = (("D", x < finish_x - 0.3), ("W", z > finish_z + 0.3))
        keys = [key for key, move in directions if move]
        state = game.keys("Shift", *keys, ticks=12, settle=1)
    check(state["finished"] and not state["hud"], "E2E-02: movement reaches finish")
    check(state["disqualified"] and "0 / 8" in state["count"], "E2E-02: disqualified at 0/8")
    check(state["statuses"].count("не взят") == 8, "E2E-02: all eight checkpoints missed")
    retry = game.keys("Enter")
    check(retry["hud"] and not retry["finished"], "E2E-02: retry from result")
    check("0 / 8" in retry["progress"] and not retry["map_open"], "E2E-02: HUD reset")


def enter_zone(game, number):
    name = f"checkpoint {number}" if number else "finish"
    before = game.request("position_before_zone", number=number)
    check(not before["inside_zone"], f"E2E-03: starts outside {name}")
    state = game.keys("W", ticks=30)
    check(state["inside_zone"], f"E2E-03: enters {name} using W")
    return state


def valid_finish(game):
    for number in range(1, 9):
        state = enter_zone(game, number)
        check(
            state["hud"] and not state["finished"] and f"{number} / 8" in state["progress"],
            f"E2E-03: checkpoint {number} counted and the attempt remains active",
        )
    result = enter_zone(game, 0)
    check(result["finished"] and not result["hud"], "E2E-03: finish shows results")
    check(not result["disqualified"] and "8 / 8" in result["count"], "E2E-03: valid finish at 8/8")
    expected = [f"КП {number} — взят" for number in range(1, 9)]
    check(result["statuses"].splitlines() == expected, "E2E-03: all eight marked as captured")
    check(game.keys(ticks=65)["result_time"] == result["result_time"], "E2E-03: time is fixed")
    retry = game.keys("Enter")
    check(
        retry["hud"] and not retry["finished"] and "0 / 8" in retry["progress"],
        "E2E-03: retry resets the result and checkpoint count",
    )


def verify(address, release, sha256, directory):
    active_executable(address, release, sha256)
    session = read_json(directory / "session.json", timeout=1)
    if (session["address"], session["release"], session["sha256"]) != (address, release, sha256):
        raise RuntimeError("The running process is from another Staging deployment")
    with (directory / "gameplay.log").open(
        "x", encoding="utf-8", buffering=1,
    ) as log, redirect_stdout(log):
        game = Game(directory, session["pid"])
        initial = game.request()
        check(initial["menu"] and not initial["hud"], f"E2E-00: connected to live PID {game.pid}")
        started = game.keys("Enter")
        check(
            started["map"] == "map_01" and started["checkpoints"] == 8
            and started["next_checkpoint"] == "Следующий КП: 1",
            "E2E-00: live Staging loaded map_01, eight checkpoints, first expected checkpoint 1",
        )
        early_finish(game, maps_and_pause(game))
        valid_finish(game)
        active_executable(address, release, sha256)
        trace = (directory / "staging.log").read_text(encoding="utf-8", errors="replace")
        check(
            not any(line.startswith(("ERROR:", "SCRIPT ERROR:")) for line in trace.splitlines()),
            "E2E: no engine errors in the running process",
        )
        print("ORIENTEERING33_GAMEPLAY_PASSED")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("address")
    parser.add_argument("release")
    parser.add_argument("sha256")
    parser.add_argument("directory", type=Path)
    arguments = parser.parse_args()
    verify(arguments.address, arguments.release, arguments.sha256, arguments.directory)
    print(f"E2E passed on the running Staging game: {arguments.directory / 'gameplay.log'}")
