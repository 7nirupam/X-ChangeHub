#!/usr/bin/env python3
"""
Unit tests for redirect URL parsing, CSRF validation, redirect URI parity,
and single-exchange guarantees in zoho_oauth_helper.py.
Uses dummy authorization codes and states only (never calls real Zoho endpoints).
"""

import io
import os
import sys
import threading
import unittest
import urllib.error
import urllib.parse
import urllib.request
from contextlib import redirect_stdout
from http.server import HTTPServer
from unittest.mock import patch

# Allow importing zoho_oauth_helper from scripts/
SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

import zoho_oauth_helper as helper  # noqa: E402


DUMMY_STATE = "dummy_csrf_state_token_12345"
DUMMY_CODE = "1000.dummy_auth_code_98765.abcdef"
DUMMY_CLIENT_ID = "1000.DUMMYCLIENTID"
DUMMY_CLIENT_SECRET = "dummy_client_secret_value"
DUMMY_REDIRECT_URI = "https://app.xchangehub.in"


class TestRedirectUrlParsing(unittest.TestCase):
    def test_full_url_code_then_state(self):
        url = f"https://app.xchangehub.in/?code={DUMMY_CODE}&state={DUMMY_STATE}&location=in"
        res = helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertEqual(res["status"], "ok")
        self.assertEqual(res["code"], DUMMY_CODE)

    def test_full_url_state_then_code_with_fragment(self):
        url = (
            f"https://app.xchangehub.in/?state={DUMMY_STATE}"
            f"&location=in&accounts-server=https%3A%2F%2Faccounts.zoho.in"
            f"&code={DUMMY_CODE}#/home"
        )
        res = helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertEqual(res["status"], "ok")
        self.assertEqual(res["code"], DUMMY_CODE)
        self.assertNotIn("#", res["code"])

    def test_full_url_state_last_before_fragment(self):
        url = f"https://app.xchangehub.in/?code={DUMMY_CODE}&location=in&state={DUMMY_STATE}#/home"
        res = helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertEqual(res["status"], "ok")
        self.assertEqual(res["code"], DUMMY_CODE)

    def test_spa_hash_routed_url_query_after_fragment(self):
        url = f"https://app.xchangehub.in/#/home?state={DUMMY_STATE}&code={DUMMY_CODE}&location=in"
        res = helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertEqual(res["status"], "ok")
        self.assertEqual(res["code"], DUMMY_CODE)

    def test_query_string_starting_with_question_mark_and_fragment(self):
        qs = f"?state={DUMMY_STATE}&code={DUMMY_CODE}&location=in#/home"
        res = helper.validate_oauth_callback(qs, DUMMY_STATE)
        self.assertEqual(res["status"], "ok")
        self.assertEqual(res["code"], DUMMY_CODE)

    def test_bare_query_string_without_question_mark(self):
        qs = f"code={DUMMY_CODE}&state={DUMMY_STATE}#/home"
        res = helper.validate_oauth_callback(qs, DUMMY_STATE)
        self.assertEqual(res["status"], "ok")
        self.assertEqual(res["code"], DUMMY_CODE)

    def test_error_parameter_with_matching_state(self):
        url = f"https://app.xchangehub.in/?error=access_denied&state={DUMMY_STATE}#/home"
        res = helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertEqual(res, {"status": "error", "error": "access_denied"})

    def test_error_parameter_with_mismatched_state_rejected_as_csrf(self):
        url = "https://app.xchangehub.in/?error=access_denied&state=wrong_state#/home"
        with self.assertRaises(ValueError) as ctx:
            helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertIn("CSRF", str(ctx.exception))
        self.assertNotIn("wrong_state", str(ctx.exception))

    def test_reject_missing_code(self):
        url = f"https://app.xchangehub.in/?state={DUMMY_STATE}&location=in#/home"
        with self.assertRaises(ValueError) as ctx:
            helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertIn("code", str(ctx.exception).lower())

    def test_reject_empty_code(self):
        url = f"https://app.xchangehub.in/?state={DUMMY_STATE}&code=#/home"
        with self.assertRaises(ValueError):
            helper.validate_oauth_callback(url, DUMMY_STATE)

    def test_reject_missing_state(self):
        url = f"https://app.xchangehub.in/?code={DUMMY_CODE}#/home"
        with self.assertRaises(ValueError) as ctx:
            helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertIn("state", str(ctx.exception).lower())

    def test_reject_duplicate_code(self):
        url = f"https://app.xchangehub.in/?state={DUMMY_STATE}&code={DUMMY_CODE}&code=second_code"
        with self.assertRaises(ValueError) as ctx:
            helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertIn("Duplicate 'code'", str(ctx.exception))
        self.assertNotIn(DUMMY_CODE, str(ctx.exception))
        self.assertNotIn("second_code", str(ctx.exception))

    def test_reject_duplicate_state(self):
        url = f"https://app.xchangehub.in/?state={DUMMY_STATE}&state=other_state&code={DUMMY_CODE}"
        with self.assertRaises(ValueError) as ctx:
            helper.validate_oauth_callback(url, DUMMY_STATE)
        self.assertIn("Duplicate 'state'", str(ctx.exception))
        self.assertNotIn(DUMMY_STATE, str(ctx.exception))

    def test_reject_csrf_mismatch_without_leaking_secrets(self):
        url = f"https://app.xchangehub.in/?state=attacker_state&code={DUMMY_CODE}"
        with self.assertRaises(ValueError) as ctx:
            helper.validate_oauth_callback(url, DUMMY_STATE)
        msg = str(ctx.exception)
        self.assertIn("CSRF", msg)
        self.assertNotIn("attacker_state", msg)
        self.assertNotIn(DUMMY_STATE, msg)
        self.assertNotIn(DUMMY_CODE, msg)

    def test_reject_empty_or_queryless_url(self):
        for bad in ["", "   ", "https://app.xchangehub.in/#/home"]:
            with self.assertRaises(ValueError):
                helper.validate_oauth_callback(bad, DUMMY_STATE)


class TestSecurityAndSingleExchange(unittest.TestCase):
    def test_build_authorization_url_matches_redirect_uri(self):
        auth_url, bound_redirect = helper.build_authorization_url(
            accounts_domain="accounts.zoho.in",
            client_id=DUMMY_CLIENT_ID,
            redirect_uri=DUMMY_REDIRECT_URI,
            scopes_formatted="ZohoMeeting.meeting.CREATE",
            state=DUMMY_STATE,
        )
        self.assertEqual(bound_redirect, DUMMY_REDIRECT_URI)
        parsed = urllib.parse.urlparse(auth_url)
        qs = urllib.parse.parse_qs(parsed.query)
        self.assertEqual(qs["redirect_uri"][0], DUMMY_REDIRECT_URI)
        self.assertEqual(qs["state"][0], DUMMY_STATE)

    def test_exchange_rejects_mismatched_redirect_uri_before_network(self):
        buf = io.StringIO()
        with patch("urllib.request.urlopen") as mock_urlopen, redirect_stdout(buf):
            success, err = helper.exchange_code_for_tokens(
                code=DUMMY_CODE,
                client_id=DUMMY_CLIENT_ID,
                client_secret=DUMMY_CLIENT_SECRET,
                redirect_uri="https://app.xchangehub.in/",
                accounts_domain="accounts.zoho.in",
                output_file="unused.json",
                expected_redirect_uri=DUMMY_REDIRECT_URI,
            )
        self.assertFalse(success)
        self.assertEqual(err, "Redirect URI mismatch")
        mock_urlopen.assert_not_called()
        output = buf.getvalue()
        self.assertNotIn(DUMMY_CODE, output)
        self.assertNotIn(DUMMY_CLIENT_SECRET, output)

    def test_interactive_paste_flow_exchanges_once_and_never_logs_secrets(self):
        pasted_url = f"https://app.xchangehub.in/?state={DUMMY_STATE}&location=in&code={DUMMY_CODE}#/home"
        buf = io.StringIO()
        with (
            patch("webbrowser.open"),
            patch("builtins.input", return_value=pasted_url),
            patch.object(helper, "exchange_code_for_tokens", return_value=(True, None)) as mock_exchange,
            redirect_stdout(buf),
        ):
            ok = helper.run_interactive_paste_flow(
                auth_url="https://accounts.zoho.in/oauth/v2/auth?dummy=1",
                expected_state=DUMMY_STATE,
                client_id=DUMMY_CLIENT_ID,
                client_secret=DUMMY_CLIENT_SECRET,
                redirect_uri=DUMMY_REDIRECT_URI,
                accounts_domain="accounts.zoho.in",
                output_file="unused.json",
                expected_redirect_uri=DUMMY_REDIRECT_URI,
            )

        self.assertTrue(ok)
        mock_exchange.assert_called_once()
        _, kwargs = mock_exchange.call_args
        self.assertEqual(kwargs["code"], DUMMY_CODE)
        self.assertEqual(kwargs["redirect_uri"], DUMMY_REDIRECT_URI)
        self.assertEqual(kwargs["expected_redirect_uri"], DUMMY_REDIRECT_URI)

        printed = buf.getvalue()
        self.assertNotIn(DUMMY_CODE, printed)
        self.assertNotIn(DUMMY_STATE, printed)
        self.assertNotIn(DUMMY_CLIENT_SECRET, printed)

    def test_local_callback_server_exchanges_code_exactly_once(self):
        local_redirect = "http://localhost:3005/oauth/callback"
        state_holder = helper.OAuthState(
            expected_state=DUMMY_STATE,
            client_id=DUMMY_CLIENT_ID,
            client_secret=DUMMY_CLIENT_SECRET,
            redirect_uri=local_redirect,
            accounts_domain="accounts.zoho.in",
            output_file="unused.json",
            expected_redirect_uri=local_redirect,
        )
        httpd = HTTPServer(("127.0.0.1", 0), None)
        httpd.RequestHandlerClass = helper.create_handler(state_holder, httpd)
        port = httpd.server_address[1]

        server_thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        server_thread.start()

        buf = io.StringIO()
        try:
            with (
                patch.object(helper, "exchange_code_for_tokens", return_value=(True, None)) as mock_exchange,
                redirect_stdout(buf),
            ):
                callback_url = f"http://127.0.0.1:{port}/oauth/callback?state={DUMMY_STATE}&code={DUMMY_CODE}"
                with urllib.request.urlopen(callback_url, timeout=5) as resp1:
                    self.assertEqual(resp1.status, 200)

                # Immediate duplicate callback before shutdown finishes must return 409 and NOT re-exchange
                try:
                    urllib.request.urlopen(callback_url, timeout=5)
                    self.fail("Expected HTTP 409 on duplicate callback")
                except urllib.error.HTTPError as http_err:
                    self.assertEqual(http_err.code, 409)

                mock_exchange.assert_called_once()
        finally:
            httpd.shutdown()
            httpd.server_close()
            server_thread.join(timeout=3)

        printed = buf.getvalue()
        self.assertNotIn(DUMMY_CODE, printed)
        self.assertNotIn(DUMMY_STATE, printed)
        self.assertNotIn(DUMMY_CLIENT_SECRET, printed)


if __name__ == "__main__":
    unittest.main(verbosity=2)
