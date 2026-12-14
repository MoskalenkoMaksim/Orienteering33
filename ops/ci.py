"""Local CI runner for the declarative pipeline in ops/pipeline.toml."""

import argparse
import hashlib
import html
import json
import msvcrt
import os
import shutil
import sqlite3
import subprocess
import sys
import time
import tomllib
from contextlib import contextmanager, ExitStack, redirect_stdout
from datetime import datetime
from pathlib import Path

from ops.environment import EXECUTABLE, Environment, digest
from ops.probe import launch_args, startup
from tests.e2e.launch import running_game


ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT / "build" / "ci"
RUNS = STATE / "runs"
ENGINE_VERSION = "4.7.2.stable"
STATUS = {
    "pending": "Ожидает", "running": "Выполняется", "passed": "Успех",
    "failed": "Ошибка", "skipped": "Пропущен", "interrupted": "Прерван",
}


def load_config():
    config = tomllib.loads((STATE / "local.toml").read_text(encoding="utf-8"))
    if config["monitor_interval"] <= 0 or config.get("startup_monitor_interval", 30) <= 0:
        raise ValueError("Monitor intervals must be positive")
    staging = (STATE / config["staging"]["directory"]).resolve()
    production = (STATE / config["production"]["directory"]).resolve()
    if staging == production or staging in production.parents or production in staging.parents:
        raise ValueError("Stage and production data directories must be separate")
    return config


def environment(config, name):
    settings = config[name]
    return Environment(name, (STATE / settings["directory"]).resolve())


@contextmanager
def deployment_lock(filename="deployment.lock"):
    with (STATE / filename).open("a+b") as lock:
        lock.seek(0)
        msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        try:
            yield
        finally:
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)


def source_files():
    manifest = tomllib.loads((ROOT / "ops/pipeline.toml").read_text(encoding="utf-8"))
    paths = subprocess.check_output(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", *manifest["source"]],
        cwd=ROOT,
    )
    return sorted({name for name in paths.decode("utf-8").split("\0") if name and (ROOT / name).is_file()})


def source_version(source, files):
    version = hashlib.sha256()
    for name in files:
        version.update(name.encode("utf-8") + b"\0" + bytes.fromhex(digest(source / name)))
    return version.hexdigest()


def command(log, args, cwd, timeout=300, env=None):
    with log.open("ab") as stream:
        stream.write(("\n> " + subprocess.list2cmdline([str(arg) for arg in args]) + "\n").encode())
        stream.flush()
        subprocess.run(
            args, cwd=cwd, stdout=stream, stderr=subprocess.STDOUT,
            timeout=timeout, check=True,
            env=dict(os.environ if env is None else env, PYTHONIOENCODING="utf-8"),
        )


def build(source, artifact, log, config):
    godot = config["godot"]
    actual = subprocess.check_output([godot, "--version"], text=True, timeout=30).strip()
    if not actual.startswith(ENGINE_VERSION + "."):
        raise RuntimeError(f"Expected Godot {ENGINE_VERSION}, got {actual}")
    version = subprocess.check_output(
        [sys.executable, "-c", "from importlib.metadata import version; print(version('gdtoolkit'))"],
        text=True,
    ).strip()
    if version != "4.5.0":
        raise RuntimeError(f"Expected gdtoolkit 4.5.0, got {version}")
    paths = ["scripts", "tests", "tools"]
    command(log, [sys.executable, "-m", "gdtoolkit.linter", *paths], source)
    command(log, [sys.executable, "-m", "gdtoolkit.formatter", "--check", *paths], source)
    command(log, [sys.executable, "-m", "unittest", "tests.test_health"], source)
    profile = artifact.parent / "profile"
    templates = profile / "Godot" / "export_templates" / ENGINE_VERSION
    templates.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(config["windows_template"], templates / "windows_release_x86_64.exe")
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile))
    godot_args = [godot, "--headless", "--path", source]
    command(log, [*godot_args, "--import"], source, env=env)
    command(log, [*godot_args, "--export-release", "Windows Desktop", artifact], source, env=env)
    if not artifact.is_file():
        raise RuntimeError("The Godot export did not create an executable")
    for suite in ("unit", "integration"):
        command(log, [sys.executable, "-m", "tests.run_godot", suite, "--godot", godot], source, env=env)
    if any(line.startswith(("SCRIPT ERROR:", "ERROR:")) for line in log.read_text(
        encoding="utf-8", errors="replace"
    ).splitlines()):
        raise RuntimeError("Godot logged an error during import, export or tests")


def write_status(directory, status):
    temporary = directory / "status.tmp"
    temporary.write_text(json.dumps(status, ensure_ascii=False, indent=2), encoding="utf-8")
    temporary.replace(directory / "status.json")
    render_run(directory, status)
    render_index()


def run_pipeline(directory, source, revision, config, environments):
    manifest = tomllib.loads((source / "ops/pipeline.toml").read_text(encoding="utf-8"))
    stages = manifest["stage"]
    artifact = directory / EXECUTABLE
    release = f"{revision[:12]}-{directory.name}"
    status = {
        "id": directory.name, "release": release, "revision": revision, "result": "running",
        "started": datetime.now().astimezone().isoformat(timespec="seconds"),
        "stages": [{"name": stage["name"], "status": "pending"} for stage in stages],
    }
    write_status(directory, status)
    sha256 = None
    verified = False
    result = "passed"
    probe_engine = config["godot"] if config.get("probe_with_godot") else None
    for index, stage in enumerate(stages):
        state = status["stages"][index]
        log = directory / f"{index + 1}.log"
        state.update(status="running")
        write_status(directory, status)
        print(f'{directory.name}  {stage["name"]}', flush=True)
        before = time.monotonic()
        try:
            match stage["command"]:
                case ["build"]:
                    build(source, artifact, log, config)
                    sha256 = digest(artifact)
                    status["sha256"] = sha256
                case ["deploy", name]:
                    if name == "production" and (
                        not verified or environments["staging"].current()["release"] != release
                    ):
                        raise RuntimeError("This release has not passed E2E on Staging")
                    target = environments[name]
                    candidate = target.prepare(release, artifact, sha256)
                    with log.open("a", encoding="utf-8") as stream:
                        if name == "production":
                            with redirect_stdout(stream):
                                startup(candidate, target.directory / "probe", probe_engine)
                        target.activate(release, sha256, "deploy")
                        stream.write(f"{target.url} release={release} sha256={sha256}\n")
                case ["e2e"]:
                    address = environments["staging"].url
                    session = directory / "e2e"
                    with running_game(
                        address, release, sha256, session, config["godot"],
                        source / "tests/e2e/gameplay.gd",
                    ) as game:
                        with log.open("a", encoding="utf-8") as stream:
                            stream.write(f"Staging game ready: PID {game.pid}\n")
                        command(log, [
                            sys.executable, "-m", "tests.e2e.staging", address,
                            release, sha256, session,
                        ], source, timeout=180)
                    verified = True
                case _:
                    raise ValueError(f'Unsupported command: {stage["command"]}')
        except Exception as error:
            with log.open("a", encoding="utf-8") as stream:
                stream.write(f"\n{type(error).__name__}: {error}\n")
            state["status"] = result = "failed"
            for remaining in status["stages"][index + 1:]:
                remaining["status"] = "skipped"
        else:
            state["status"] = "passed"
        state["seconds"] = round(time.monotonic() - before, 2)
        write_status(directory, status)
        if result == "failed":
            break
    status["result"] = result
    write_status(directory, status)
    print(f"{directory.name}  {STATUS[result]}", flush=True)


def write_page(path, page, refresh=False):
    refresh_tag = '<meta http-equiv="refresh" content="4">' if refresh else ""
    document = (
        '<!doctype html><html lang="ru"><meta charset="utf-8">'
        '<title>Orienteering33 Local CI</title>' + refresh_tag
        + '<style>body{max-width:960px;margin:48px auto;padding:0 24px;font:18px system-ui;'
        'color:#182630;background:#f6f8fa}table{width:100%;border-collapse:collapse;'
        'background:white}th,td{text-align:left;padding:16px;border-bottom:1px solid #d5dfe6}'
        'a{color:#145691}.passed{color:#047544}.failed{color:#b0202b}.skipped{color:#556271}'
        'span{font-weight:700}</style><main>' + page + "</main></html>"
    )
    temporary = path.with_suffix(".tmp")
    temporary.write_text(document, encoding="utf-8")
    temporary.replace(path)


def render_run(directory, run):
    rows = []
    for index, stage in enumerate(run["stages"], 1):
        code = stage["status"]
        log = f'<a href="{index}.log">Журнал</a>' if (directory / f"{index}.log").exists() else ""
        duration = f'{stage["seconds"]:.2f} с' if "seconds" in stage else "—"
        rows.append(
            f'<tr><td>{index}</td><td>{html.escape(stage["name"])}</td>'
            f'<td><span class="{code}">{STATUS[code]}</span></td><td>{duration}</td><td>{log}</td></tr>'
        )
    page = (
        '<a href="../../index.html">Все прогоны</a><h1>Orienteering33 Local CI</h1>'
        f'<h2>Прогон <span class="{run["result"]}">{STATUS[run["result"]]}</span></h2>'
        f'<p>{run["started"]} · версия <code>{run["release"]}</code></p>'
        '<table><thead><tr><th>№</th><th>Шаг пайплайна</th><th>Статус</th>'
        '<th>Время</th><th>Детали</th></tr></thead><tbody>'
        + "".join(rows)
        + "</tbody></table>"
    )
    write_page(directory / "index.html", page, run["result"] == "running")


def render_index():
    items = []
    for path in sorted(RUNS.glob("*/status.json"), reverse=True):
        if not (path.parent / "index.html").is_file():
            continue
        run = json.loads(path.read_text(encoding="utf-8"))
        items.append(
            f'<li><a href="runs/{run["id"]}/index.html">{run["id"]}</a> '
            f'· {run["release"]} · {STATUS[run["result"]]}</li>'
        )
    page = "<h1>Orienteering33 Local CI</h1><h2>Прогоны пайплайна</h2><ul>" + "".join(items) + "</ul>"
    write_page(STATE / "index.html", page, refresh=True)

def watch(config, once):
    RUNS.mkdir(parents=True, exist_ok=True)
    with deployment_lock("runner.lock"), ExitStack() as servers:
        latest = None
        for path in sorted(RUNS.glob("*/status.json"), reverse=True):
            run = json.loads(path.read_text(encoding="utf-8"))
            if latest is None:
                latest = run
            if run["result"] == "running":
                run["result"] = "interrupted"
                for stage in run["stages"]:
                    if stage["status"] == "running":
                        stage["status"] = "interrupted"
                    elif stage["status"] == "pending":
                        stage["status"] = "skipped"
                write_status(path.parent, run)
        render_index()
        environments = {name: environment(config, name) for name in ("staging", "production")}
        probe_engine = config["godot"] if config.get("probe_with_godot") else None
        for target in environments.values():
            servers.callback(target.monitor(
                config["monitor_interval"], config.get("startup_monitor_interval", 30), probe_engine,
            ))
        print(f"Orienteering33 Local CI  {(STATE / 'index.html').as_uri()}", flush=True)
        previous = latest["revision"] if latest and not once and latest["result"] in {"passed", "failed"} else None
        while True:
            try:
                files = source_files()
                release = source_version(ROOT, files)
                if release != previous:
                    with deployment_lock():
                        directory = RUNS / datetime.now().strftime("%Y%m%dT%H%M%S.%f")
                        source = directory / "source"
                        for name in files:
                            target = source / name
                            target.parent.mkdir(parents=True, exist_ok=True)
                            shutil.copyfile(ROOT / name, target)
                        if source_version(source, files) != release or source_files() != files:
                            print("Source changed during snapshot; retrying", flush=True)
                        else:
                            run_pipeline(directory, source, release, config, environments)
                            previous = release
                            if once:
                                return 0 if json.loads((directory / "status.json").read_text(encoding="utf-8"))["result"] == "passed" else 1
            except (FileNotFoundError, PermissionError) as error:
                if once:
                    raise
                print(f"Waiting to retry: {error}", flush=True)
            time.sleep(2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subcommands = parser.add_subparsers(dest="action", required=True)
    subcommands.add_parser("watch", help="start both environments and watch for source changes")
    subcommands.add_parser("run", help="start both environments for a single CI/CD run")
    subcommands.add_parser("health", help="check the two running environments")
    play = subcommands.add_parser("play", help="launch the active release from the selected environment")
    play.add_argument("environment", choices=("staging", "production"))
    rollback = subcommands.add_parser("rollback", help="activate a previously deployed release")
    rollback.add_argument("environment", choices=("staging", "production"))
    rollback.add_argument("--version")
    args = parser.parse_args()
    config = load_config()
    if args.action in {"watch", "run"}:
        return watch(config, once=args.action == "run")
    if args.action == "rollback":
        with deployment_lock():
            print(environment(config, args.environment).rollback(args.version))
        return 0
    if args.action == "play":
        target = environment(config, args.environment)
        active = target.ready_release()
        if active is None:
            parser.exit(1, f"{args.environment}: no active release\n")
        profile = target.directory / "player"
        profile.mkdir(exist_ok=True)
        executable = target.executable(active["release"])
        subprocess.Popen(
            launch_args(executable, config["godot"] if config.get("probe_with_godot") else None),
            cwd=executable.parent,
            env=dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile)),
        )
        return 0
    failed = False
    for name in ("staging", "production"):
        try:
            target = environment(config, name)
            report = target.health(config["monitor_interval"], config.get("startup_monitor_interval", 30))
        except (OSError, sqlite3.Error, RuntimeError) as error:
            report = {"environment": name, "status": "unavailable", "error": str(error)}
        print(json.dumps(report))
        failed |= report["status"] != "ready"
    return int(failed)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
