#!/usr/bin/env python3
"""
Project: Unfathomably federation qualification
File: test_live_federation_api_security.py
Purpose: Verify live audit URL and bearer-token redirect boundaries.
Responsibilities: Loopback exception coverage and redirect refusal tests.
Does not contact public services or use production credentials.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import importlib.util
from pathlib import Path
import sys
import threading
import unittest

MODULE = Path(__file__).resolve().parents[1] / "live-federation-compat-audit.py"
SPEC = importlib.util.spec_from_file_location("live_federation_compat_audit", MODULE)
AUDIT = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = AUDIT
SPEC.loader.exec_module(AUDIT)


class FederationAuditApiSecurityTest(unittest.TestCase):
    def test_requires_https_except_for_loopback_test_targets(self):
        for url in (
            "https://social.example.net",
            "http://localhost:8080",
            "http://127.0.0.1:8080",
            "http://[::1]:8080",
        ):
            self.assertEqual(AUDIT.validate_base_url(url), url)

        for url in (
            "http://social.example.net",
            "ftp://localhost/resource",
            "https://user:secret@social.example.net",
            "https://social.example.net?token=value",
            "https://social.example.net#fragment",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                AUDIT.validate_base_url(url)

    def test_bearer_token_request_does_not_follow_redirect(self):
        received_target_requests = []

        class TargetHandler(BaseHTTPRequestHandler):
            def do_GET(self):
                received_target_requests.append(self.headers.get("authorization"))
                self.send_response(200)
                self.end_headers()

            def log_message(self, format_string, *args):
                pass

        target = ThreadingHTTPServer(("127.0.0.1", 0), TargetHandler)
        target_thread = threading.Thread(target=target.serve_forever, daemon=True)
        target_thread.start()
        target_url = f"http://127.0.0.1:{target.server_port}/capture"

        class RedirectHandler(BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(302)
                self.send_header("Location", target_url)
                self.end_headers()

            def log_message(self, format_string, *args):
                pass

        redirect = ThreadingHTTPServer(("127.0.0.1", 0), RedirectHandler)
        redirect_thread = threading.Thread(target=redirect.serve_forever, daemon=True)
        redirect_thread.start()

        try:
            client = AUDIT.ApiClient(
                f"http://127.0.0.1:{redirect.server_port}", "test-secret", 2
            )
            with self.assertRaises(AUDIT.ApiError):
                client.request("GET", "/resource")

            self.assertEqual(received_target_requests, [])
        finally:
            redirect.shutdown()
            redirect.server_close()
            target.shutdown()
            target.server_close()
            redirect_thread.join(timeout=2)
            target_thread.join(timeout=2)


if __name__ == "__main__":
    unittest.main()

# end of test_live_federation_api_security.py
