#!/usr/bin/env python3
"""
Unit tests for zoho_meeting_diagnostic.py using dummy tokens and mocked HTTP responses.
Verifies secret redaction, PII stripping, India DC resolution, and read-only token handling.
"""

import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import MagicMock, patch

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

import zoho_meeting_diagnostic as diag  # noqa: E402


DUMMY_REFRESH = "1000.dummy_refresh_secret_value_001"
DUMMY_ACCESS = "1000.dummy_access_secret_value_002"
DUMMY_CLIENT_ID = "1000.DUMMY_CLIENT_ID"
DUMMY_CLIENT_SECRET = "dummy_client_secret_999"
DUMMY_EMAIL = "private.user@example.com"


class TestZohoMeetingDiagnostic(unittest.TestCase):
    def test_resolve_india_domains_from_zohoapis_in(self):
        acc, meet = diag.resolve_zoho_domains("https://www.zohoapis.in")
        self.assertEqual(acc, "accounts.zoho.in")
        self.assertEqual(meet, "meeting.zoho.in")

    def test_sanitize_user_details_strips_pii(self):
        raw = {
            "userDetails": {
                "redirectionServer": "meeting.zoho.in",
                "displayName": "Private Name",
                "zuid": 12345678,
                "zsoid": 87654321,
                "primaryEmail": DUMMY_EMAIL,
                "isAdmin": True,
                "status": "ACTIVE",
            }
        }
        sanitized = diag.sanitize_user_details_response(raw)
        self.assertEqual(sanitized["zsoid"], 87654321)
        self.assertEqual(sanitized["zuid"], 12345678)
        self.assertEqual(sanitized["redirectionServer"], "meeting.zoho.in")
        self.assertEqual(sanitized["account_status"], {"isAdmin": True, "status": "ACTIVE"})
        serialized = json.dumps(sanitized)
        self.assertNotIn(DUMMY_EMAIL, serialized)
        self.assertNotIn("Private Name", serialized)

    def test_requires_x_zsource_without_guessing(self):
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tf:
            json.dump({"refresh_token": DUMMY_REFRESH, "api_domain": "https://www.zohoapis.in"}, tf)
            tf_path = tf.name

        try:
            buf = io.StringIO()
            with redirect_stdout(buf):
                report = diag.run_diagnostic(
                    tokens_path=tf_path,
                    client_id=DUMMY_CLIENT_ID,
                    client_secret=DUMMY_CLIENT_SECRET,
                    x_zsource=None,
                    non_interactive=True,
                )
            self.assertFalse(report["success"])
            self.assertTrue(report.get("blocked"))
            self.assertIn("X-ZSOURCE", " ".join(report["missing"]))
            self.assertNotIn(DUMMY_REFRESH, buf.getvalue())
            self.assertNotIn(DUMMY_CLIENT_SECRET, buf.getvalue())
        finally:
            os.remove(tf_path)

    def test_full_diagnostic_flow_never_logs_secrets_or_pii_and_keeps_tokens_unchanged(self):
        initial_tokens = {
            "refresh_token": DUMMY_REFRESH,
            "access_token": "old_token",
            "api_domain": "https://www.zohoapis.in",
        }
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tf:
            json.dump(initial_tokens, tf)
            tf_path = tf.name

        try:
            with open(tf_path, "r", encoding="utf-8") as f:
                before_content = f.read()

            token_resp = MagicMock()
            token_resp.status = 200
            token_resp.read.return_value = json.dumps({
                "access_token": DUMMY_ACCESS,
                "api_domain": "https://www.zohoapis.in",
                "token_type": "Bearer",
                "expires_in": 3600,
            }).encode("utf-8")
            token_resp.__enter__.return_value = token_resp

            user_resp = MagicMock()
            user_resp.status = 200
            user_resp.read.return_value = json.dumps({
                "userDetails": {
                    "zsoid": 99887766,
                    "zuid": 11223344,
                    "redirectionServer": "meeting.zoho.in",
                    "primaryEmail": DUMMY_EMAIL,
                    "displayName": "Secret User",
                    "isAdmin": True,
                }
            }).encode("utf-8")
            user_resp.__enter__.return_value = user_resp

            buf = io.StringIO()
            with patch("urllib.request.urlopen", side_effect=[token_resp, user_resp]) as mock_open, redirect_stdout(buf):
                report = diag.run_diagnostic(
                    tokens_path=tf_path,
                    client_id=DUMMY_CLIENT_ID,
                    client_secret=DUMMY_CLIENT_SECRET,
                    x_zsource="XchangeHub",
                    non_interactive=True,
                )

            self.assertTrue(report["success"])
            self.assertEqual(report["http_status"], 200)
            self.assertEqual(report["api_domain"], "https://meeting.zoho.in")
            self.assertEqual(report["zsoid"], 99887766)
            self.assertEqual(report["zuid"], 11223344)
            self.assertEqual(report["redirectionServer"], "meeting.zoho.in")

            # Verify Authorization and X-ZSOURCE headers sent on GET /api/v2/user.json
            get_req = mock_open.call_args_list[1][0][0]
            self.assertEqual(get_req.full_url, "https://meeting.zoho.in/api/v2/user.json")
            self.assertEqual(get_req.get_header("Authorization"), f"Zoho-oauthtoken {DUMMY_ACCESS}")
            self.assertEqual(get_req.get_header("X-zsource"), "XchangeHub")

            # Verify zero secrets or PII printed
            printed = buf.getvalue()
            for secret in (DUMMY_REFRESH, DUMMY_ACCESS, DUMMY_CLIENT_SECRET, DUMMY_EMAIL, "Secret User"):
                self.assertNotIn(secret, printed)

            # Verify zoho_tokens.json was not modified
            with open(tf_path, "r", encoding="utf-8") as f:
                after_content = f.read()
            self.assertEqual(before_content, after_content)
        finally:
            os.remove(tf_path)


if __name__ == "__main__":
    unittest.main(verbosity=2)
