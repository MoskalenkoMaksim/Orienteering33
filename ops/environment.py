"""Local release delivery, deployment history and availability monitoring."""

import hashlib
import json
import logging
import shutil
import sqlite3
import subprocess
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from logging.handlers import RotatingFileHandler
from pathlib import Path
from threading import Event, Thread

from ops.probe import startup


EXECUTABLE = "Orienteering33.exe"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


class Environment:
    def __init__(self, name, directory):
        self.name = name
        self.directory = directory
        self.releases = directory / "releases"
        self.releases.mkdir(parents=True, exist_ok=True)
        self.database = directory / "deployments.sqlite3"
        self.url = self.database.as_uri()
        self.logger = logging.getLogger(f"delivery.{name}")
        self.logger.setLevel(logging.INFO)
        handler = RotatingFileHandler(
            directory / "delivery.log", maxBytes=1_000_000, backupCount=3, encoding="utf-8"
        )
        handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
        self.logger.addHandler(handler)
        self.metrics = {"requests": 0, "errors": 0, "response_ms_total": 0.0}
        self.migrate()

    @contextmanager
    def connect(self):
        connection = sqlite3.connect(self.database)
        connection.row_factory = sqlite3.Row
        try:
            with connection:
                yield connection
        finally:
            connection.close()

    def migrate(self):
        with self.connect() as db:
            db.execute("BEGIN IMMEDIATE")
            schema = db.execute("PRAGMA user_version").fetchone()[0]
            if schema > 2:
                raise RuntimeError(f"Unsupported deployment database schema: {schema}")
            if schema == 0:
                db.execute(
                    """CREATE TABLE deployments (
                        id INTEGER PRIMARY KEY,
                        release TEXT NOT NULL,
                        sha256 TEXT NOT NULL,
                        size INTEGER NOT NULL,
                        operation TEXT NOT NULL,
                        applied_at TEXT NOT NULL
                    )"""
                )
                db.execute("PRAGMA user_version = 1")
            if schema < 2:
                db.execute("CREATE TABLE contour (name TEXT NOT NULL)")
                db.execute("INSERT INTO contour VALUES (?)", (self.name,))
                db.execute("PRAGMA user_version = 2")
            if db.execute("SELECT name FROM contour").fetchone()[0] != self.name:
                raise RuntimeError(f"Incorrect environment database: {self.database}")

    def current(self):
        with self.connect() as db:
            row = db.execute("SELECT * FROM deployments ORDER BY id DESC LIMIT 1").fetchone()
        return dict(row) if row else None

    def executable(self, release):
        return self.releases / release / EXECUTABLE

    def prepare(self, release, source, sha256):
        self.migrate()
        target = self.executable(release)
        target.parent.mkdir(exist_ok=True)
        if not target.exists():
            temporary = target.with_suffix(".tmp")
            try:
                shutil.copyfile(source, temporary)
                if digest(temporary) != sha256:
                    raise RuntimeError("Deployment copy failed SHA-256 verification")
                temporary.replace(target)
            finally:
                temporary.unlink(missing_ok=True)
        return target

    def rollback(self, version=None):
        current = self.current()
        if current is None:
            raise RuntimeError("Nothing has been deployed")
        with self.connect() as db:
            if version is None:
                row = db.execute(
                    "SELECT * FROM deployments WHERE release != ? ORDER BY id DESC LIMIT 1",
                    (current["release"],),
                ).fetchone()
            else:
                row = db.execute(
                    "SELECT * FROM deployments WHERE release = ? ORDER BY id DESC LIMIT 1",
                    (version,),
                ).fetchone()
        if row is None:
            raise RuntimeError("Requested rollback version is absent from deployment history")
        self.activate(row["release"], row["sha256"], "rollback")
        return row["release"]

    def activate(self, release, sha256, operation):
        target = self.executable(release)
        if digest(target) != sha256:
            raise RuntimeError(f"Invalid digest for {release}")
        with self.connect() as db:
            db.execute(
                """INSERT INTO deployments(release, sha256, size, operation, applied_at)
                   VALUES (?, ?, ?, ?, ?)""",
                (release, sha256, target.stat().st_size, operation, datetime.now(timezone.utc).isoformat()),
            )
        self.logger.info("%s release=%s sha256=%s", operation, release, sha256)

    def ready_release(self):
        row = self.current()
        return row if row and self.artifact_ready(row) else None

    def artifact_ready(self, row):
        executable = self.executable(row["release"])
        try:
            return executable.stat().st_size == row["size"] and digest(executable) == row["sha256"]
        except OSError:
            return False

    def health(self, interval, startup_interval):
        active = self.current()
        artifact_ready = active is not None and self.artifact_ready(active)
        runtime = {"status": "pending", "checked_at": None}
        monitor_checked_at = None
        try:
            report = json.loads((self.directory / "health.json").read_text(encoding="utf-8"))
            monitor_checked_at = report["checked_at"]
            probe = report["runtime"]
            max_age = max(15, 3 * interval)
            monitor_fresh = self.sample_is_fresh(monitor_checked_at, max_age)
            if not monitor_fresh:
                runtime["status"] = "stale"
            if active and probe and probe.get("deployment_id") == active["id"]:
                runtime = dict(probe)
                if (
                    not monitor_fresh
                    or not self.sample_is_fresh(probe["checked_at"], startup_interval + max_age)
                ):
                    runtime["status"] = "stale"
        except (OSError, AttributeError, KeyError, TypeError, ValueError):
            runtime = {"status": "unknown", "checked_at": None}

        status = "unavailable"
        if artifact_ready:
            status = runtime["status"]
        return {
            "environment": self.name, "address": self.url, "status": status, "deployment": active,
            "artifact": {"status": "ready" if artifact_ready else "unavailable"},
            "monitor_checked_at": monitor_checked_at, "runtime": runtime,
        }

    @staticmethod
    def sample_is_fresh(timestamp, max_age):
        checked_at = datetime.fromisoformat(timestamp)
        return 0 <= (datetime.now(timezone.utc) - checked_at).total_seconds() <= max_age

    def monitor(self, interval, startup_interval, godot=None):
        stopped = Event()

        def sample():
            last_status = None
            last_deployment = None
            runtime = None
            next_startup = 0
            startup_checks = startup_errors = successful_ms = 0
            while not stopped.is_set():
                started = time.perf_counter()
                row = None
                try:
                    row = self.ready_release()
                except (OSError, sqlite3.Error):
                    self.logger.exception("Availability probe failed")
                status = "ready" if row else "unavailable"
                elapsed = (time.perf_counter() - started) * 1000
                self.metrics["requests"] += 1
                self.metrics["errors"] += int(row is None)
                self.metrics["response_ms_total"] += elapsed
                requests = self.metrics["requests"]
                report = {
                    "environment": self.name, "address": self.url, "status": status,
                    "release": row["release"] if row else None,
                    "checked_at": datetime.now(timezone.utc).isoformat(),
                    "checks": requests, "failed_checks": self.metrics["errors"],
                    "last_response_ms": elapsed,
                    "mean_response_ms": self.metrics["response_ms_total"] / requests,
                    "error_rate": self.metrics["errors"] / requests,
                }
                release = report["release"]
                deployment_id = row["id"] if row else None
                if row and (deployment_id != last_deployment or time.monotonic() >= next_startup):
                    startup_checks += 1
                    launched = time.perf_counter()
                    try:
                        startup(
                            self.executable(release), self.directory / "monitor",
                            godot, show_trace=False,
                        )
                    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
                        startup_errors += 1
                        runtime = {"status": "unavailable", "startup_ms": None}
                        self.logger.warning("startup_failed release=%s error=%s", release, error)
                    else:
                        startup_ms = (time.perf_counter() - launched) * 1000
                        successful_ms += startup_ms
                        runtime = {"status": "ready", "startup_ms": round(startup_ms, 2)}
                        self.logger.info("startup_ok release=%s startup_ms=%.2f", release, startup_ms)
                    runtime.update(
                        release=release,
                        deployment_id=deployment_id,
                        checked_at=datetime.now(timezone.utc).isoformat(),
                        checks=startup_checks,
                        failed_checks=startup_errors,
                        error_rate=startup_errors / startup_checks,
                        mean_successful_startup_ms=round(
                            successful_ms / max(startup_checks - startup_errors, 1), 2
                        ) if startup_checks > startup_errors else None,
                    )
                    next_startup = time.monotonic() + startup_interval
                report["runtime"] = runtime if row else None
                last_deployment = deployment_id
                temporary = self.directory / "health.tmp"
                try:
                    temporary.write_text(json.dumps(report, indent=2), encoding="utf-8")
                    temporary.replace(self.directory / "health.json")
                except OSError:
                    self.logger.exception("Could not save availability report")
                if status != last_status:
                    log = self.logger.info if row else self.logger.warning
                    log("availability=%s release=%s response_ms=%.2f", status, report["release"], elapsed)
                    last_status = status
                stopped.wait(interval)

        thread = Thread(target=sample, daemon=True)
        thread.start()

        def stop():
            stopped.set()
            thread.join()

        return stop
