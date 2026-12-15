"""Integration test for the actual packaged Python protocol (no GUI needed)."""
import json
import pathlib
import subprocess
import sys
import unittest


class WorkerTest(unittest.TestCase):
    def test_resident_protocol(self):
        script = pathlib.Path(__file__).resolve().parents[1] / "src/gestures-plugin/package/tools/action_worker.py"
        worker = subprocess.Popen([sys.executable, "-u", str(script)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            def run(code, value=""):
                worker.stdin.write(json.dumps({"code": code, "input": value}).encode("utf-8") + b"\n")
                worker.stdin.flush()
                return json.loads(worker.stdout.readline())

            first = run("import os; result = os.getpid()")
            second = run("import os; result = os.getpid()")
            self.assertTrue(first["ok"])
            self.assertEqual(first, second)
            self.assertEqual(run("print('not protocol'); result = input_text[::-1]", "中文123"),
                             {"ok": True, "result": "321文中"})
            self.assertTrue(run("x = 1; result = x")["ok"])
            self.assertFalse(run("result = x")["ok"])
            self.assertFalse(run("raise ValueError('test error')")["ok"])
            self.assertFalse(run("result = input()")["ok"])
            self.assertFalse(run("pass")["ok"])
            self.assertEqual(run("result = int(input_text) + 1", "42"), {"ok": True, "result": "43"})
        finally:
            worker.stdin.close()
            try:
                worker.wait(timeout=5)
            except subprocess.TimeoutExpired:
                worker.kill()
                worker.wait()
            worker.stdout.close()
            worker.stderr.close()


if __name__ == "__main__":
    unittest.main()
