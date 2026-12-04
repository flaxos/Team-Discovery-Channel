"""CLI contract checks for tools/level_authoring.py (plan & mission subcommands)."""
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

CLI = Path(__file__).resolve().parents[1] / "level_authoring.py"
SPEC = importlib.util.spec_from_file_location("level_authoring", CLI)
cli = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(cli)


class LevelAuthoringCliContract(unittest.TestCase):
    def test_mission_subcommands_build_expected_engine_requests(self):
        with tempfile.TemporaryDirectory(prefix="tdc-cli-test-") as tmp:
            req_path = Path(tmp) / "apply.json"
            req_path.write_text(json.dumps({"version": 1, "operations": []}), encoding="utf-8")
            seen = []

            def fake_run_engine(_godot, request, timeout=180):
                seen.append(request)
                return {"ok": True, "version": 1}

            with mock.patch.object(cli, "prepare", return_value={"ok": True, "version": 1}):
                with mock.patch.object(cli, "run_engine", side_effect=fake_run_engine):
                    with mock.patch("sys.stdout", new_callable=io.StringIO):
                        rc1 = cli.main(["mission", "inspect", "--mission", "client/resources/missions/alpha_site_rescue.tres"])
                        rc2 = cli.main(["mission", "validate", "--mission", "client/resources/missions/alpha_site_rescue.tres"])
                        rc3 = cli.main([
                            "mission", "apply",
                            "--mission", "client/resources/missions/alpha_site_rescue.tres",
                            "--request", str(req_path),
                            "--output", "user://out_mission.tres",
                            "--overwrite",
                        ])
            self.assertEqual((rc1, rc2, rc3), (0, 0, 0))
            self.assertEqual(seen[0]["command"], "mission_inspect")
            self.assertEqual(seen[0]["mission"], "res://resources/missions/alpha_site_rescue.tres")
            self.assertEqual(seen[1]["command"], "mission_validate")
            self.assertEqual(seen[2]["command"], "mission_apply")
            self.assertEqual(seen[2]["output"], "user://out_mission.tres")
            self.assertTrue(seen[2]["overwrite"])
            self.assertEqual(seen[2]["transaction"], {"version": 1, "operations": []})

    def test_plan_forwards_failure_return_code(self):
        with tempfile.TemporaryDirectory(prefix="tdc-cli-plan-") as tmp:
            req_path = Path(tmp) / "plan.json"
            req_path.write_text(json.dumps({"rooms": [], "links": []}), encoding="utf-8")
            with mock.patch.object(cli, "prepare", return_value={"ok": True, "version": 1}):
                with mock.patch.object(
                    cli,
                    "run_engine",
                    return_value={"ok": False, "version": 1, "errors": [{"code": "requirements_not_met"}]},
                ):
                    with mock.patch("sys.stdout", new_callable=io.StringIO) as buf:
                        rc = cli.main(["plan", "--request", str(req_path), "--output", "user://should_not_save.tres"])
            self.assertEqual(rc, 1)
            payload = json.loads(buf.getvalue())
            self.assertFalse(payload["ok"])
            self.assertEqual(payload["errors"][0]["code"], "requirements_not_met")


if __name__ == "__main__":
    unittest.main()
