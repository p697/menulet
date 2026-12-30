"""The cloud checks' own scripts: python3 -m unittest discover -s scripts/tests -p 'test_ci.py'"""
import importlib.util
import json
import os
import pathlib
import subprocess
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent.parent / "ci"


def load(name):
    spec = importlib.util.spec_from_file_location(name, HERE / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def job(status="completed", conclusion=None, runner="", minutes=1):
    return {"status": status, "conclusion": conclusion, "runner_name": runner,
            "started_at": "2026-12-30T03:00:00Z", "completed_at": f"2026-12-30T03:{minutes:02}:01Z"}


class Requeue(unittest.TestCase):
    def step(self, status, *jobs, waited=0, ours=False):
        return load("requeue").next_step({"status": status}, list(jobs), waited, ours)

    def test_only_a_job_without_a_machine_is_asked_again(self):
        self.assertEqual(self.step("queued", job("queued"), waited=5), "wait")
        self.assertEqual(self.step("queued", job("queued"), waited=99), "cancel")
        self.assertEqual(self.step("queued", waited=99), "wait")
        self.assertEqual(self.step("in_progress", job("in_progress", runner="Mac 1"), waited=99), "started")
        self.assertEqual(self.step("completed", job(conclusion="cancelled"), ours=True), "rerun")
        self.assertEqual(self.step("completed", job(conclusion="failure", minutes=15)), "rerun")
        self.assertEqual(self.step("completed", job(conclusion="cancelled", runner="Mac 1"), ours=True), "rerun")

    def test_a_run_cancelled_for_a_newer_commit_stays_cancelled(self):
        self.assertEqual(self.step("completed", job(conclusion="cancelled")), "done")

    def test_a_result_stands(self):
        self.assertEqual(self.step("completed", job(conclusion="success", runner="Mac 1")), "done")
        self.assertEqual(self.step("completed", job(conclusion="failure", runner="Mac 1")), "done")
        self.assertEqual(self.step("completed", job(conclusion="cancelled", runner="Mac 1")), "done")
        self.assertEqual(self.step("completed", job(conclusion="failure", runner="Mac 1"), job(conclusion="cancelled")), "done")

    def test_the_taps_stand_behind_the_short_checks(self):
        in_line = load("requeue").in_line
        self.assertEqual(in_line({"ios-simulator.yml", "ios-kit.yml", "ios-build.yml"}), ["ios-build.yml", "ios-kit.yml"])
        self.assertEqual(in_line({"ios-simulator.yml"}), ["ios-simulator.yml"])


class Dates(unittest.TestCase):
    def test_only_unchanged_files_get_their_old_date(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            for name in ("same.swift", "changed.swift"):
                (root / name).write_text("one")
                os.utime(root / name, (1_000, 1_000))
            subprocess.run("git init -q . && git add .", shell=True, cwd=root, check=True)
            run = lambda step: subprocess.run(["python3", str(HERE / "dates.py"), step, "notes.json", "."], cwd=root, check=True,
                                              capture_output=True)
            run("save")
            (root / "changed.swift").write_text("two")
            os.utime(root / "same.swift")
            run("restore")
            self.assertEqual((root / "same.swift").stat().st_mtime, 1_000)
            self.assertGreater((root / "changed.swift").stat().st_mtime, 1_000)
            self.assertEqual(len(json.loads((root / "notes.json").read_text())), 2)


if __name__ == "__main__":
    unittest.main()
