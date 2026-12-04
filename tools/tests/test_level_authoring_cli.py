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

    def test_mission_run_validates_before_running_and_supports_headless_and_gui(self):
        with mock.patch.object(cli, "prepare", return_value={"ok": True, "version": 1}):
            with mock.patch.object(
                cli,
                "run_engine",
                return_value={"ok": False, "version": 1, "errors": [{"code": "missing_return_gate_anchor"}]},
            ):
                with mock.patch.object(cli, "run_draft_engine") as mock_draft:
                    with mock.patch("sys.stdout", new_callable=io.StringIO) as buf:
                        rc = cli.main(["mission", "run", "--mission", "user://broken.tres"])
                self.assertEqual(rc, 1)
                mock_draft.assert_not_called()
                self.assertEqual(json.loads(buf.getvalue())["errors"][0]["code"], "missing_return_gate_anchor")

            seen_draft = {}

            def fake_draft(_godot, mission, seed, output_timeline=None, timeout=120):
                seen_draft.update(mission=mission, seed=seed, output_timeline=output_timeline, timeout=timeout)
                return {"ok": True, "version": 1, "timeline": [{"seq": 1, "kind": "orders_authorized"}]}

            with mock.patch.object(cli, "run_engine", return_value={"ok": True, "version": 1}):
                with mock.patch.object(cli, "run_draft_engine", side_effect=fake_draft):
                    with mock.patch("sys.stdout", new_callable=io.StringIO) as buf:
                        rc_ok = cli.main([
                            "mission", "run",
                            "--mission", "client/resources/missions/goauld_infiltration.tres",
                            "--seed", "57",
                            "--output-timeline", "build/sprint57/tl.json",
                        ])
                self.assertEqual(rc_ok, 0)
                self.assertEqual(seen_draft["mission"], "res://resources/missions/goauld_infiltration.tres")
                self.assertEqual(seen_draft["seed"], 57)
                self.assertTrue(json.loads(buf.getvalue())["ok"])

            popen_calls = []

            class DummyProc:
                pid = 43210

            def fake_popen(cmd, stdout=None, stderr=None):
                popen_calls.append(cmd)
                return DummyProc()

            with mock.patch.object(cli, "run_engine", return_value={"ok": True, "version": 1}):
                with mock.patch.object(cli.subprocess, "Popen", side_effect=fake_popen):
                    with mock.patch("sys.stdout", new_callable=io.StringIO) as buf:
                        rc_gui = cli.main([
                            "mission", "run",
                            "--mission", "client/resources/missions/alpha_site_rescue.tres",
                            "--seed", "99",
                            "--gui",
                        ])
                self.assertEqual(rc_gui, 0)
                self.assertEqual(json.loads(buf.getvalue())["pid"], 43210)
                self.assertIn("--mission-draft", popen_calls[0])
                self.assertIn("res://resources/missions/alpha_site_rescue.tres", popen_calls[0])
                self.assertIn("--auto-start", popen_calls[0])


if __name__ == "__main__":
    unittest.main()
