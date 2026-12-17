"""Valida o medidor com um servidor local efêmero, independente da API real."""

from contextlib import redirect_stderr, redirect_stdout
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from io import StringIO
import json
from threading import Thread
import unittest

import load


class StubHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def do_GET(self):
        body = self.server.payload
        self.send_response(self.server.response_code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        if self.server.request_id:
            self.send_header("X-Request-Id", "a-technical-id")
        self.end_headers()
        self.wfile.write(body)


class LoadTests(unittest.TestCase):
    def run_local(self, path, payload, status=200, with_id=True):
        with ThreadingHTTPServer(("127.0.0.1", 0), StubHandler) as server:
            server.response_code = status
            server.payload = payload
            server.request_id = with_id
            thread = Thread(target=server.serve_forever, args=(0.01,))
            thread.start()
            output = StringIO()
            try:
                with redirect_stdout(output):
                    exit_status = load.main([
                        "--port", str(server.server_port), "--path", path,
                        "--concurrency", "3", "--warmup", "5", "--requests", "11",
                    ])
            finally:
                server.shutdown()
                thread.join()
        return exit_status, json.loads(output.getvalue())

    def test_percentiles(self):
        self.assertEqual({"p50": 50, "p95": 95, "p99": 99}, load.percentiles(range(100, 0, -1)))
        self.assertEqual({"p50": None, "p95": None, "p99": None}, load.percentiles([]))

    def test_warmup_is_separate(self):
        for path, expected in load.EXPECTED.items():
            status, report = self.run_local(path, json.dumps(expected).encode())
            self.assertEqual(status, 0)
            self.assertEqual(report["configuration"]["concurrency"], 3)
            self.assertEqual(report["warmup"]["successes"], 5)
            self.assertEqual(report["sample"]["successes"], 11)
            self.assertEqual(report["sample"]["statuses"], {"200": 11})

    def test_http_failures_do_not_improve_latency(self):
        status, report = self.run_local("/ready", b'{"code":"not_ready"}', 503)
        self.assertEqual(status, 1)
        self.assertEqual(report["sample"]["statuses"], {"503": 11})
        self.assertIsNone(report["sample"]["success_latency_ms"]["p95"])

    def test_bad_responses_are_reported(self):
        for payload, with_id, expected in [
            (b"{}", True, "invalid_response"),
            (b"not-json", True, "invalid_response"),
            (b'{"status":"ok"}', False, "missing_request_id"),
        ]:
            status, report = self.run_local("/health", payload, with_id=with_id)
            self.assertEqual(status, 1)
            self.assertEqual(report["sample"]["errors"], {expected: 11})

    def test_limits(self):
        for args in (["--path", "/"], ["--concurrency", "65"], ["--timeout", "nan"],
                     ["--requests", "0"], ["--port", "65536"], ["--warmup", "-1"]):
            with self.assertRaises(SystemExit), redirect_stderr(StringIO()):
                load.main(args)


if __name__ == "__main__":
    unittest.main()
