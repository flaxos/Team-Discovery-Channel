from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

REPO = Path(__file__).resolve().parents[2]
EXPORT_DIR = Path(os.environ.get("TDC_EXPORT_SMOKE_DIR", REPO / "build" / "sprint68-export")).resolve()
EXPORT_BIN = EXPORT_DIR / "stargate-sg-extraction.x86_64"
EXPORT_PCK = EXPORT_DIR / "stargate-sg-extraction.pck"
CLIENT_DIR = REPO / "client"
SMOKE_CLIENT_SCRIPT = "res://tests/support/linux_export_smoke_client.gd"
PORT = 19971


def _find_godot() -> str | None:
    env = os.environ.get("GODOT_BIN")
    if env:
        return env
    for candidate in (Path.home() / "bin" / "godot", shutil.which("godot"), shutil.which("godot4")):
        if candidate and Path(str(candidate)).exists():
            return str(candidate)
    return None


class LinuxExportSmokeTest(unittest.TestCase):
    @unittest.skipUnless(
        EXPORT_BIN.exists() and EXPORT_PCK.exists(),
        f"Linux release export artifacts missing in {EXPORT_DIR} (run --export-release \"Linux\" locally)",
    )
    def test_exported_dedicated_server_accepts_client_and_shuts_down(self) -> None:
        godot_bin = _find_godot()
        self.assertIsNotNone(godot_bin, "Godot binary required to launch client probe")

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            srv_log = tmp_path / "dedicated_export.log"
            cli_log = tmp_path / "smoke_client.log"

            srv_cmd = [
                str(EXPORT_BIN),
                "--headless",
                "--fixed-fps",
                "60",
                "--log-file",
                str(srv_log),
                "--",
                "--dedicated",
                "--mission",
                "campaign_dominion",
                "--port",
                str(PORT),
                "--auto-start",
            ]
            srv = subprocess.Popen(
                srv_cmd,
                cwd=EXPORT_BIN.parent,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            try:
                time.sleep(1.0)
                cli_cmd = [
                    str(godot_bin),
                    "--headless",
                    "--fixed-fps",
                    "60",
                    "--path",
                    str(CLIENT_DIR),
                    "--log-file",
                    str(cli_log),
                    "--script",
                    SMOKE_CLIENT_SCRIPT,
                    "--",
                    "--port",
                    str(PORT),
                ]
                cli = subprocess.run(
                    cli_cmd,
                    cwd=REPO,
                    capture_output=True,
                    text=True,
                    timeout=55,
                    check=False,
                )
                self.assertEqual(
                    cli.returncode,
                    0,
                    f"Smoke client failed (rc={cli.returncode}):\nSTDOUT:\n{cli.stdout}\nLOG:\n{cli_log.read_text(errors='replace') if cli_log.exists() else ''}",
                )
                self.assertIn("LINUX_EXPORT_SMOKE: PASS", cli.stdout + "\n" + (cli_log.read_text(errors="replace") if cli_log.exists() else ""))
                # Ensure dedicated server remained alive throughout client session
                self.assertIsNone(srv.poll(), "Exported dedicated server exited unexpectedly before shutdown")
            finally:
                srv.terminate()
                try:
                    srv.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    srv.kill()
                    srv.wait(timeout=5)


if __name__ == "__main__":
    unittest.main()
