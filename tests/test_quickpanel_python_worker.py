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
                             {"ok": True, "result": "321文中", "stdout": "not protocol\n", "stderr": ""})
            streams = run("import sys; print('out'); print('err', file=sys.stderr); result = 1")
            self.assertEqual(streams["stdout"], "out\n")
            self.assertEqual(streams["stderr"], "err\n")
            failure = run("print('before error'); raise ValueError('test error')")
            self.assertFalse(failure["ok"])
            self.assertEqual(failure["stdout"], "before error\n")
            self.assertIn("ValueError: test error", failure["error"])
            self.assertIn("<QuickPanel Python>", failure["error"])
            syntax = run("def invalid(:")
            self.assertFalse(syntax["ok"])
            self.assertIn("SyntaxError", syntax["error"])
            bounded = run("print('a' * 100000); result = 'ok'")
            self.assertTrue(bounded["ok"])
            self.assertLess(len(bounded["stdout"]), 8300)
            self.assertIn("[output truncated]", bounded["stdout"])
            self.assertTrue(run("x = 1; result = x")["ok"])
            self.assertFalse(run("result = x")["ok"])
            self.assertFalse(run("raise ValueError('test error')")["ok"])
            self.assertFalse(run("result = input()")["ok"])
            self.assertFalse(run("pass")["ok"])
            self.assertEqual(run("result = int(input_text) + 1", "42"), {"ok": True, "result": "43", "stdout": "", "stderr": ""})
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
