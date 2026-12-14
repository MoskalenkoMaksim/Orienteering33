"""Launch the installed game and read its startup diagnostics."""

import json
import os
import subprocess


def launch_args(executable, godot=None):
    return [godot, "--main-pack", executable] if godot else [executable]


def startup(executable, directory, godot=None, show_trace=True):
    directory.mkdir(parents=True, exist_ok=True)
    log = directory / "godot.log"
    log.unlink(missing_ok=True)
    completed = subprocess.run(
        [*launch_args(executable, godot), "--headless", "--log-file", log, "--", "--verify-installation"],
        cwd=directory,
        timeout=120,
        env=dict(os.environ, APPDATA=str(directory), LOCALAPPDATA=str(directory)),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.STDOUT,
    )
    trace = log.read_text(encoding="utf-8", errors="replace")
    if show_trace:
        print(trace, end="")
    completed.check_returncode()
    if any(line.startswith(("ERROR:", "SCRIPT ERROR:")) for line in trace.splitlines()):
        raise RuntimeError("The exported game logged an error")
    marker = "ORIENTEERING33_READY "
    for line in trace.splitlines():
        if line.startswith(marker):
            return json.loads(line[len(marker):])
    raise RuntimeError("The game did not report readiness")
