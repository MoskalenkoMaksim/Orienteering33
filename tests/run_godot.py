"""Run the Godot unit or integration suite from the source project."""

import argparse
import os
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SUITES = {
    "unit": ("timer_service", "score_manager", "game_manager", "map_config"),
    "integration": ("checkpoints",),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=SUITES)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--import-project", action="store_true")
    args = parser.parse_args()
    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=build, prefix="godot-tests-") as profile:
        env = dict(os.environ, APPDATA=profile, LOCALAPPDATA=profile)
        steps = (["--import"],) if args.import_project else ()
        steps += tuple([f"res://tests/{scene}.tscn"] for scene in SUITES[args.suite])
        for step in steps:
            print(f"Godot {args.suite}: {step[0]}", flush=True)
            result = subprocess.run(
                [args.godot, "--headless", "--path", ROOT, *step],
                env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                encoding="utf-8", errors="replace", timeout=120,
            )
            print(result.stdout, end="", flush=True)
            if result.returncode or any(
                line.startswith(("ERROR:", "SCRIPT ERROR:")) for line in result.stdout.splitlines()
            ):
                return result.returncode or 1
    print(f"Godot {args.suite}: passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
