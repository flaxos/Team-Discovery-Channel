"""Runner failure contracts, independent of installed Godot and game fixtures."""
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import unittest
import xml.etree.ElementTree as ET

RUNNER = Path(__file__).resolve().parents[1] / 'run_godot_tests.py'
SPEC = importlib.util.spec_from_file_location('runner', RUNNER)
runner = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(runner)


class RunnerContract(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='runner-contract-')
        self.root = Path(self.temp.name)
        (self.root / 'tests').mkdir()
        (self.root / 'project.godot').write_text('config_version=5\n')
        for name in ['test_pass', 'test_failure', 'test_crash', 'test_timeout', 'test_keybinding_restart',
                     'test_par_1', 'test_par_2', 'test_par_3', 'test_par_4', 'test_sprint68_dominion_benchmark']:
            (self.root / 'tests' / (name + '.gd')).write_text('fixture\n')
        self.fake = self.root / 'godot'
        self.fake.write_text('''#!/usr/bin/env python3
import os, pathlib, sys, time
if '--version' in sys.argv:
    print(os.environ.get('FAKE_VERSION', '4.4.1.stable.fixture')); sys.exit(0)
if '--editor' in sys.argv:
    if '--import' not in sys.argv: print('SCRIPT ERROR: import must wait for resources (--import)'); sys.exit(0)
    print('SCRIPT ERROR: fixture import failure' if os.environ.get('FAKE_IMPORT_ERROR') else 'Imported'); sys.exit(0)
script = sys.argv[sys.argv.index('--script') + 1]
shared = pathlib.Path(os.environ['FAKE_CONCURRENCY_DIR']) if os.environ.get('FAKE_CONCURRENCY_DIR') else None
if script.endswith('test_sprint68_dominion_benchmark.gd'):
    assert shared is not None and not list(shared.glob('worker-*')), 'Benchmark overlapped ordinary suite'
    marker = shared / 'benchmark-active'
    marker.touch(); time.sleep(0.05)
    assert not list(shared.glob('worker-*')), 'Ordinary suite started during benchmark'
    marker.unlink()
    if os.environ.get('FAKE_BENCHMARK_ERROR'): print('ERROR: benchmark failed'); sys.exit(0)
if script.endswith('test_failure.gd'): print('SCRIPT ERROR: Assertion failed: deliberate failure'); print('ALL PASSED'); sys.exit(0)
if script.endswith('test_crash.gd'): sys.exit(139)
if script.endswith('test_timeout.gd'): time.sleep(2)
if script.endswith('test_keybinding_restart.gd'):
    marker = pathlib.Path(os.environ['XDG_DATA_HOME']) / 'persisted'
    if '--write' in sys.argv: marker.write_text('saved')
    else: assert marker.read_text() == 'saved'
if '/test_par_' in script:
    shared_marker = shared / ('worker-' + str(os.getpid())) if shared else None
    if shared_marker:
        assert not (shared / 'benchmark-active').exists(), 'Ordinary suite overlapped benchmark'
        shared_marker.touch()
    marker = pathlib.Path(os.environ['XDG_DATA_HOME']) / 'isolated'
    assert not marker.exists(), 'Parallel suite must have isolated XDG_DATA_HOME'
    marker.write_text(script)
    time.sleep(0.2)
    if shared_marker:
        assert not (shared / 'benchmark-active').exists(), 'Benchmark started during ordinary suite'
        shared_marker.unlink()
print('PASS fixture GODOT=' + os.environ.get('GODOT', ''))
''')
        self.fake.chmod(0o755)

    def tearDown(self):
        self.temp.cleanup()

    def run_fixture(self, suite, extra=(), env=None):
        output = self.root / 'results'
        command = [sys.executable, str(RUNNER), '--project', str(self.root), '--godot', str(self.fake),
                   '--output', str(output), '--timeout', '0.2', suite, *extra]
        result = subprocess.run(command, capture_output=True, text=True, env=dict(os.environ, **(env or {})), timeout=10)
        return result, json.loads((output / 'summary.json').read_text())

    def test_success_and_artifacts(self):
        result, report = self.run_fixture('test_pass')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(report['passed'])
        self.assertFalse(report['graphical_uat'])
        self.assertEqual(ET.parse(self.root / 'results/junit.xml').getroot().attrib['failures'], '0')

    def test_engine_path_is_exported_to_nested_tools(self):
        # test_level_authoring runs tools/level_authoring.py, which reads GODOT; an engine that is
        # not on PATH (hosted CI) must still be the one those nested calls use.
        result, _report = self.run_fixture('test_pass', env={'GODOT': 'not-the-engine', 'PATH': os.defpath})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('GODOT=' + str(self.fake), (self.root / 'results/test_pass.log').read_text())

    def test_assertion_with_zero_exit_fails(self):
        result, report = self.run_fixture('test_failure')
        self.assertEqual(result.returncode, 1)
        self.assertFalse(report['passed'])
        self.assertIn('ALL PASSED', (self.root / 'results/test_failure.log').read_text())

    def test_import_error_with_zero_exit_fails_before_tests(self):
        result, report = self.run_fixture('test_pass', env={'FAKE_IMPORT_ERROR': '1'})
        self.assertEqual(result.returncode, 1)
        self.assertEqual([entry['name'] for entry in report['results']], ['project-import'])

    def test_wrong_engine_is_rejected(self):
        result, report = self.run_fixture('test_pass', env={'FAKE_VERSION': '4.5.stable.fixture'})
        self.assertEqual(result.returncode, 1)
        self.assertEqual(report['results'][0]['name'], 'engine-version')

    def test_crash_fails(self):
        result, report = self.run_fixture('test_crash')
        self.assertEqual(result.returncode, 1)
        self.assertEqual(report['results'][-1]['returncode'], 139)

    def test_timeout_fails(self):
        result, report = self.run_fixture('test_timeout')
        self.assertEqual(result.returncode, 1)
        self.assertTrue(report['results'][-1]['timed_out'])

    def test_persistence_uses_two_processes_with_shared_isolated_user_data(self):
        result, report = self.run_fixture('test_keybinding_restart')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual([entry['name'] for entry in report['results']][-2:],
                         ['test_keybinding_restart--write', 'test_keybinding_restart--read'])

    def test_full_inventory_excludes_nothing(self):
        self.assertEqual(runner.select_suites(self.root, 'full', []), runner.inventory(self.root))

    def test_ansi_engine_error_is_not_hidden(self):
        self.assertTrue(runner.failed_output('\x1b[31mERROR: bad\x1b[0m'))

    def test_parallel_jobs_runs_concurrently_with_isolation_and_deterministic_order(self):
        output = self.root / 'results_par'
        suites = ['test_par_1', 'test_par_2', 'test_par_3', 'test_par_4', 'test_keybinding_restart']
        command = [sys.executable, str(RUNNER), '--project', str(self.root), '--godot', str(self.fake),
                   '--output', str(output), '--timeout', '5', '--jobs', '4', *suites]
        start = time.monotonic()
        result = subprocess.run(command, capture_output=True, text=True, timeout=15)
        elapsed = time.monotonic() - start
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        report = json.loads((output / 'summary.json').read_text())
        self.assertTrue(report['passed'])
        self.assertEqual(report['jobs'], 4)
        self.assertEqual(
            [entry['name'] for entry in report['results']],
            ['project-import', 'test_par_1', 'test_par_2', 'test_par_3', 'test_par_4',
             'test_keybinding_restart--write', 'test_keybinding_restart--read'],
        )
        # 4 suites sleeping 0.2s each run in ~0.2-0.4s under --jobs 4 instead of >= 0.8s serial.
        self.assertLess(elapsed, 0.75, f'Expected concurrent execution under --jobs 4, took {elapsed:.3f}s')

    def test_parallel_jobs_reports_failures_crashes_and_timeouts(self):
        output = self.root / 'results_par_fail'
        suites = ['test_pass', 'test_failure', 'test_crash', 'test_timeout']
        command = [sys.executable, str(RUNNER), '--project', str(self.root), '--godot', str(self.fake),
                   '--output', str(output), '--timeout', '0.2', '--jobs', '4', *suites]
        result = subprocess.run(command, capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode, 1)
        report = json.loads((output / 'summary.json').read_text())
        self.assertFalse(report['passed'])
        by_name = {entry['name']: entry for entry in report['results']}
        self.assertTrue(by_name['test_pass']['passed'])
        self.assertFalse(by_name['test_failure']['passed'])
        self.assertEqual(by_name['test_crash']['returncode'], 139)
        self.assertTrue(by_name['test_timeout']['timed_out'])

    def test_benchmark_waits_for_workers_and_preserves_failure_verdict(self):
        shared = self.root / 'concurrency'
        shared.mkdir()
        suites = ['test_par_1', 'test_par_2', 'test_sprint68_dominion_benchmark', 'test_par_3', 'test_par_4']
        for fail in (False, True):
            with self.subTest(benchmark_error=fail):
                output = self.root / 'results_benchmark'
                command = [sys.executable, str(RUNNER), '--project', str(self.root), '--godot', str(self.fake),
                           '--output', str(output), '--timeout', '5', '--jobs', '4', *suites]
                result = subprocess.run(command, capture_output=True, text=True, timeout=10,
                    env=dict(os.environ, FAKE_CONCURRENCY_DIR=str(shared), FAKE_BENCHMARK_ERROR='1' if fail else ''))
                report = json.loads((output / 'summary.json').read_text())
                self.assertEqual(result.returncode, int(fail), result.stdout + result.stderr)
                self.assertEqual(report['passed'], not fail)
                self.assertEqual(report['exclusive_suites'], ['test_sprint68_dominion_benchmark'])
                self.assertEqual([r['name'] for r in report['results']], ['project-import', *suites])
                self.assertTrue(all(r['passed'] for r in report['results'] if r['name'] != suites[2]))
                self.assertEqual(next(r['passed'] for r in report['results'] if r['name'] == suites[2]), not fail)

    def test_single_and_multiplayer_shards_cover_real_inventory_exactly(self):
        client = Path(__file__).resolve().parents[2] / 'client'
        full = runner.select_suites(client, 'full', [])
        single = runner.select_suites(client, 'single', [])
        multiplayer = runner.select_suites(client, 'multiplayer', [])
        self.assertEqual(set(single) & set(multiplayer), set())
        self.assertEqual(sorted(single + multiplayer), full)
        self.assertEqual([name for name in single if 'dedicated' in name], [], 'Dedicated suites must run in multiplayer profile')
        mp_smoke = runner.select_suites(client, 'mp-smoke', [])
        self.assertEqual(mp_smoke, list(runner.MP_SMOKE), 'All MP_SMOKE suites must exist in client/tests')
        self.assertTrue(set(mp_smoke).issubset(set(multiplayer)), 'mp-smoke suites must belong to multiplayer profile')

        single_shards = [runner.shard_suites(single, idx, 2) for idx in range(1, 3)]
        mp_shards = [runner.shard_suites(multiplayer, idx, 5) for idx in range(1, 6)]
        all_sharded = [name for shard in (*single_shards, *mp_shards) for name in shard]
        self.assertEqual(len(all_sharded), len(set(all_sharded)), 'Shards must not overlap')
        self.assertEqual(sorted(all_sharded), full, 'CI shards must cover full inventory with zero omissions')
        for bad in ('0/2', '3/2', '1/0', 'abc'):
            with self.assertRaises(ValueError):
                runner.parse_shard(bad)

    def test_zero_duplicate_network_ports_across_test_suites(self):
        tests_dir = Path(__file__).resolve().parents[2] / 'client' / 'tests'
        ports: dict[int, list[str]] = {}
        for path in sorted(tests_dir.glob('test_*.gd')):
            text = path.read_text()
            code_lines = [line.split('#', 1)[0] for line in text.splitlines()]
            code = '\n'.join(code_lines)
            found: set[int] = set()
            for match in re.finditer(r'\b(19\d{3})\b', code):
                port = int(match.group(1))
                found.add(port)
                if 'port() + 10' in code:
                    found.add(port + 10)
            for port in sorted(found):
                ports.setdefault(port, []).append(path.name)
        collisions = {port: owners for port, owners in ports.items() if len(owners) > 1}
        self.assertEqual(collisions, {}, f'Duplicate 19xxx test ports would collide under --jobs: {collisions}')


if __name__ == '__main__':
    unittest.main()
