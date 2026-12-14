import json
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

from ops.environment import Environment, digest


class HealthTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name).resolve()
        self.environment = Environment("staging", self.directory)
        handler = self.environment.logger.handlers[-1]
        self.addCleanup(handler.close)
        self.addCleanup(self.environment.logger.removeHandler, handler)
        self.executable = self.environment.executable("current")
        self.executable.parent.mkdir()
        self.executable.write_bytes(b"valid")
        self.sha256 = digest(self.executable)
        self.environment.activate("current", self.sha256, "deploy")

    def report(self, status="ready", *, monitor_age=0, probe_age=0):
        now = datetime.now(timezone.utc)
        report = {
            "checked_at": (now - timedelta(seconds=monitor_age)).isoformat(),
            "runtime": {
                "status": status, "release": "current",
                "deployment_id": self.environment.current()["id"],
                "checked_at": (now - timedelta(seconds=probe_age)).isoformat(),
            },
        }
        (self.directory / "health.json").write_text(json.dumps(report), encoding="utf-8")

    def test_detects_same_size_corruption_after_successful_probe(self):
        self.report()
        self.assertEqual(self.environment.health(5, 30)["status"], "ready")
        self.executable.write_bytes(b"wrong")
        health = self.environment.health(5, 30)
        self.assertEqual(health["status"], "unavailable")
        self.assertEqual(health["artifact"]["status"], "unavailable")
        self.assertEqual(health["runtime"]["status"], "ready")
        self.assertIsNone(self.environment.ready_release())

    def test_separates_runtime_failure_from_integrity(self):
        self.report("unavailable")
        health = self.environment.health(5, 30)
        self.assertEqual(health["status"], "unavailable")
        self.assertEqual(health["artifact"]["status"], "ready")
        self.assertIsNotNone(health["runtime"]["checked_at"])

    def test_rejects_missing_or_stale_monitor_data(self):
        self.assertEqual(self.environment.health(5, 30)["status"], "unknown")
        for ages in ({"monitor_age": 16}, {"probe_age": 46}):
            with self.subTest(**ages):
                self.report(**ages)
                self.assertEqual(self.environment.health(5, 30)["status"], "stale")

    def test_requires_fresh_probe_after_reactivation(self):
        self.report()
        self.environment.activate("current", self.sha256, "rollback")
        self.assertEqual(self.environment.health(5, 30)["status"], "pending")
