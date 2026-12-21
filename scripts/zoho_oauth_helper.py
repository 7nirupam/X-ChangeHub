#!/usr/bin/env python3
"""
Zoho OAuth 2.0 Local Token Exchange Utility
-------------------------------------------
Supports:
1. Production Redirect URI (e.g., https://app.xchangehub.in):
   - Opens Zoho authorization in browser.
   - Accepts the redirected URL / callback query from browser address bar.
2. Local Loopback Redirect URI (e.g., http://localhost:3005/oauth/callback):
   - Binds callback server strictly to 127.0.0.1 on port 3005.
   - Listens for automated callback and shuts down upon completion.

Security Specifications:
- Cryptographically secure OAuth state parameter for CSRF validation.
- Zero logging of authorization codes, access tokens, refresh tokens, or client secrets.
- Verification of refresh token receipt without displaying sensitive values.
- Immediate code exchange with Zoho OAuth token endpoint.
- Secure terminal input (hidden entry for client secret via getpass).
"""

import sys
import os
import time
import json
import secrets
import hmac
import html
import getpass
import argparse
import webbrowser
import threading
import urllib.parse
import urllib.request
import urllib.error
from http.server import HTTPServer, BaseHTTPRequestHandler

BIND_HOST = "127.0.0.1"
BIND_PORT = 3005
DEFAULT_LOCAL_REDIRECT_URI = f"http://localhost:{BIND_PORT}/oauth/callback"
DEFAULT_REMOTE_REDIRECT_URI = "https://app.xchangehub.in"


def _extract_single_param(query_params, name):
    """
    Extracts a single non-empty parameter from parsed query parameters.
    Returns None if absent; raises ValueError if duplicated or empty.
    """
    if name not in query_params:
        return None
    values = query_params[name]
    if len(values) > 1:
        raise ValueError(f"Duplicate '{name}' parameter detected in redirect URL.")
    value = values[0].strip()
    if not value:
        raise ValueError(f"Parameter '{name}' in redirect URL is empty.")
    return value


def parse_oauth_redirect_input(raw_input):
    """
    Parses a full redirect URL, callback path, or query string (with or without
    leading '?'), cleanly stripping URL fragments such as '#/home'.

    Also supports SPA hash-routed URLs where the query string appears inside the
    fragment (e.g. 'https://app.xchangehub.in/#/home?state=...&code=...').

    Returns a dict with keys: code, state, error, scope.
    Raises ValueError on empty input, missing query string, invalid code format,
    or duplicate/empty required parameters.
    """
    if raw_input is None:
        raise ValueError("Redirect URL or query string cannot be empty.")

    text = raw_input.strip()
    if not text:
        raise ValueError("Redirect URL or query string cannot be empty.")

    parsed = urllib.parse.urlparse(text)
    query_str = parsed.query

    # Fallback for SPA hash-routing like https://app.xchangehub.in/#/home?code=...&state=...
    if not query_str and parsed.fragment and "?" in parsed.fragment:
        query_str = urllib.parse.urlparse(parsed.fragment).query

    # Fallback for bare query strings without leading '?' (e.g. "state=...&code=...#/home")
    if not query_str and not parsed.scheme and not text.startswith(("?", "/")):
        before_fragment = text.split("#", 1)[0]
        if "=" in before_fragment and "/" not in before_fragment.split("=", 1)[0]:
            query_str = urllib.parse.urlparse("?" + text).query

    if not query_str:
        raise ValueError("No query parameters found in the provided redirect URL.")

    query_params = urllib.parse.parse_qs(query_str, keep_blank_values=True)

    error = _extract_single_param(query_params, "error")
    state = _extract_single_param(query_params, "state")
    code = _extract_single_param(query_params, "code")

    scope = None
    if "scope" in query_params and query_params["scope"]:
        raw_scope = query_params["scope"][0].strip()
        scope = raw_scope or None

    if code is not None and ("#" in code or any(ch.isspace() for ch in code)):
        raise ValueError("Authorization code contains invalid characters or unstripped fragment.")

    return {
        "code": code,
        "state": state,
        "error": error,
        "scope": scope,
    }


def validate_oauth_callback(raw_input, expected_state):
    """
    Parses redirect input and enforces CSRF state validation as well as
    presence and uniqueness of 'code' / 'state' / 'error'.

    Returns {"status": "ok", "code": str, "scope": str | None}
    or {"status": "error", "error": str}.
    Raises ValueError on validation/CSRF failure.
    """
    if not expected_state:
        raise ValueError("Expected OAuth state must not be empty.")

    params = parse_oauth_redirect_input(raw_input)
    received_state = params["state"]
    error = params["error"]
    code = params["code"]

    # If state is present, always verify it first (even on error responses)
    if received_state is not None and not hmac.compare_digest(received_state, expected_state):
        raise ValueError("CSRF state validation failed. Received state does not match expected state.")

    if error is not None:
        return {"status": "error", "error": error}

    if received_state is None:
        raise ValueError("Missing 'state' parameter in redirect URL (CSRF validation failed).")

    if code is None:
        raise ValueError("Missing 'code' parameter in redirect URL.")

    return {
        "status": "ok",
        "code": code,
        "scope": params["scope"],
    }


def build_authorization_url(accounts_domain, client_id, redirect_uri, scopes_formatted, state):
    """
    Builds the Zoho OAuth 2.0 authorization URL and returns (auth_url, redirect_uri).
    """
    auth_params = urllib.parse.urlencode({
        "scope": scopes_formatted,
        "client_id": client_id,
        "response_type": "code",
        "access_type": "offline",
        "redirect_uri": redirect_uri,
        "state": state,
        "prompt": "consent"
    })
    auth_url = f"https://{accounts_domain}/oauth/v2/auth?{auth_params}"
    return auth_url, redirect_uri


def exchange_code_for_tokens(
    code,
    client_id,
    client_secret,
    redirect_uri,
    accounts_domain,
    output_file,
    scope=None,
    expected_redirect_uri=None,
):
    """
    Exchanges authorization code for access and refresh tokens.
    Verifies redirect_uri parity and refresh token receipt without printing secrets.
    """
    if expected_redirect_uri is not None and not hmac.compare_digest(redirect_uri, expected_redirect_uri):
        print("[SECURITY ALERT] Redirect URI mismatch between authorization request and token exchange.")
        return False, "Redirect URI mismatch"

    print("\n[INFO] Immediately exchanging authorization code for OAuth tokens...")
    token_url = f"https://{accounts_domain}/oauth/v2/token"
    post_data = urllib.parse.urlencode({
        "code": code,
        "client_id": client_id,
        "client_secret": client_secret,
        "redirect_uri": redirect_uri,
        "grant_type": "authorization_code"
    }).encode("utf-8")

    req = urllib.request.Request(
        token_url,
        data=post_data,
        headers={
            "Content-Type": "application/x-www-form-urlencoded",
            "User-Agent": "XChangeHub-OAuthUtility/1.0"
        },
        method="POST"
    )

    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            resp_bytes = resp.read()
            token_response = json.loads(resp_bytes.decode("utf-8"))
    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8", errors="replace")
        print(f"[ERROR] Token exchange failed with HTTP status {e.code}.")
        try:
            err_json = json.loads(err_body)
            if "error" in err_json:
                print(f"[ERROR] Reason: {err_json['error']}")
        except Exception:
            pass
        return False, f"HTTP Error {e.code}"
    except Exception as e:
        print(f"[ERROR] Connection error during token exchange: {e}")
        return False, str(e)

    if "error" in token_response:
        error_desc = token_response.get("error", "Unknown error")
        print(f"[ERROR] Token exchange failed: {error_desc}")
        return False, str(error_desc)

    refresh_token = token_response.get("refresh_token")
    access_token = token_response.get("access_token")

    if refresh_token:
        print("\n" + "=" * 66)
        print("[SUCCESS] Refresh token was received and verified successfully!")
        print(f"[STATUS]  Refresh token status: VALID (Length: {len(refresh_token)} characters)")
        print(f"[STATUS]  Access token status:  RECEIVED (Length: {len(access_token) if access_token else 0} characters)")
        print(f"[STATUS]  Token type:           {token_response.get('token_type', 'Bearer')}")
        print(f"[STATUS]  Expires in:           {token_response.get('expires_in', 'N/A')} seconds")
        print(f"[STATUS]  API Domain:           {token_response.get('api_domain', 'N/A')}")
        print("[SECURITY] Token values are intentionally hidden from terminal output.")
        print("=" * 66)

        save_payload = {
            "token_type": token_response.get("token_type", "Bearer"),
            "access_token": access_token,
            "refresh_token": refresh_token,
            "api_domain": token_response.get("api_domain"),
            "expires_in": token_response.get("expires_in"),
            "scope": scope or token_response.get("scope"),
            "retrieved_at": time.strftime("%Y-%m-%d %H:%M:%SZ", time.gmtime())
        }

        output_path = os.path.abspath(output_file)
        try:
            with open(output_path, "w", encoding="utf-8") as f:
                json.dump(save_payload, f, indent=2)
            print(f"[INFO] Tokens securely saved to: {output_path}")
        except Exception as ex:
            print(f"[WARNING] Could not write tokens to file: {ex}")

        return True, None
    else:
        print("\n" + "=" * 66)
        print("[WARNING] Access token was received, but NO refresh token was returned.")
        print("[EXPLANATION] Zoho only issues a refresh token when 'access_type=offline'")
        print("              and 'prompt=consent' are included, or if this is the first")
        print("              authorization by the user.")
        print("=" * 66)
        return False, "No refresh token returned by Zoho"


class OAuthState:
    def __init__(
        self,
        expected_state,
        client_id,
        client_secret,
        redirect_uri,
        accounts_domain,
        output_file,
        expected_redirect_uri=None,
    ):
        self.expected_state = expected_state
        self.client_id = client_id
        self.client_secret = client_secret
        self.redirect_uri = redirect_uri
        self.expected_redirect_uri = expected_redirect_uri or redirect_uri
        self.accounts_domain = accounts_domain
        self.output_file = output_file
        self.lock = threading.Lock()
        self.exchange_attempted = False
        self.completed = False
        self.success = False
        self.error_message = None


def create_handler(oauth_state, server_instance):
    class ZohoCallbackHandler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            # Suppress default request logging to avoid printing URLs with sensitive query strings
            pass

        def do_GET(self):
            parsed_url = urllib.parse.urlparse(self.path)

            # Verify route
            if parsed_url.path != "/oauth/callback":
                self.send_response(404)
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"404 Not Found")
                return

            with oauth_state.lock:
                if oauth_state.exchange_attempted or oauth_state.completed:
                    self.send_response(409)
                    self.send_header("Content-Type", "text/html")
                    self.end_headers()
                    self.wfile.write(b"<h1>409 Conflict</h1><p>Authorization callback already processed.</p>")
                    return

                print("\n[INFO] Received incoming authorization callback at /oauth/callback (URL sanitized).")

                try:
                    validation_result = validate_oauth_callback(self.path, oauth_state.expected_state)
                except ValueError as err:
                    err_msg = str(err)
                    oauth_state.error_message = err_msg
                    is_csrf = "CSRF" in err_msg
                    if is_csrf:
                        print(f"[SECURITY ALERT] {err_msg}")
                        self.send_response(403)
                        self.send_header("Content-Type", "text/html")
                        self.end_headers()
                        self.wfile.write(b"<h1>403 Forbidden</h1><p>State validation failed. Potential CSRF detected.</p>")
                    else:
                        print(f"[ERROR] {err_msg}")
                        self.send_response(400)
                        self.send_header("Content-Type", "text/html")
                        self.end_headers()
                        self.wfile.write(f"<h1>Bad Request</h1><p>{html.escape(err_msg)}</p>".encode("utf-8"))
                    self._schedule_shutdown()
                    return

                if validation_result["status"] == "error":
                    error = validation_result["error"]
                    oauth_state.error_message = f"Zoho returned error: {error}"
                    print(f"[ERROR] Authorization denied by Zoho: {error}")
                    self.send_response(400)
                    self.send_header("Content-Type", "text/html")
                    self.end_headers()
                    escaped_err = html.escape(error)
                    self.wfile.write(f"<h1>Authorization Error</h1><p>{escaped_err}</p>".encode("utf-8"))
                    self._schedule_shutdown()
                    return

                # Mark exchange_attempted before exchanging so the code can only be exchanged once
                oauth_state.exchange_attempted = True

            print("[INFO] CSRF state validated successfully.")

            # 2. Immediate single-use token exchange
            success, err = exchange_code_for_tokens(
                code=validation_result["code"],
                client_id=oauth_state.client_id,
                client_secret=oauth_state.client_secret,
                redirect_uri=oauth_state.redirect_uri,
                accounts_domain=oauth_state.accounts_domain,
                output_file=oauth_state.output_file,
                scope=validation_result["scope"],
                expected_redirect_uri=oauth_state.expected_redirect_uri,
            )

            oauth_state.success = success
            oauth_state.error_message = err

            if success:
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.end_headers()
                self.wfile.write(b"""
                    <html>
                    <body style="font-family: sans-serif; text-align: center; padding: 50px; background: #f0fdf4; color: #166534;">
                        <div style="max-width: 500px; margin: 0 auto; background: white; padding: 30px; border-radius: 8px; box-shadow: 0 4px 6px -1px rgba(0,0,0,0.1);">
                            <h2>Authorization & Token Exchange Complete!</h2>
                            <p>Your refresh token has been received and verified successfully.</p>
                            <p style="font-size: 13px; color: #6b7280;">The local callback server is shutting down now.</p>
                            <p>You may safely close this browser window and return to your terminal.</p>
                        </div>
                    </body>
                    </html>
                """)
            else:
                self.send_response(400)
                self.send_header("Content-Type", "text/html")
                self.end_headers()
                self.wfile.write(b"<h1>Token Exchange Failed</h1><p>Check terminal logs for details.</p>")

            self._schedule_shutdown()

        def _schedule_shutdown(self):
            oauth_state.completed = True
            def shutdown_server():
                time.sleep(1.5)
                server_instance.shutdown()
            threading.Thread(target=shutdown_server, daemon=True).start()

    return ZohoCallbackHandler


def run_interactive_paste_flow(
    auth_url,
    expected_state,
    client_id,
    client_secret,
    redirect_uri,
    accounts_domain,
    output_file,
    expected_redirect_uri=None,
):
    """
    Handles OAuth exchange when redirect URI points to a remote domain like https://app.xchangehub.in.
    The browser redirects to that URL, and the user pastes the resulting browser address or query string.
    """
    expected_redirect_uri = expected_redirect_uri or redirect_uri
    if not hmac.compare_digest(redirect_uri, expected_redirect_uri):
        print("[SECURITY ALERT] Redirect URI mismatch between authorization request and exchange flow.")
        return False

    print("\n[+] Opening Zoho authorization URL in your default browser...")
    print("If your browser does not open automatically, visit this URL:\n")
    print(auth_url)
    print("\n" + "-" * 68)

    try:
        webbrowser.open(auth_url)
    except Exception:
        pass

    print("\n[ACTION REQUIRED]:")
    print("1. Log in to Zoho and click 'Accept' on the consent screen.")
    print(f"2. Your browser will redirect to: {redirect_uri}/?code=...&state=...")
    print("3. Copy the FULL URL from your browser's address bar and paste it below.\n")

    exchange_attempted = False

    while True:
        raw_input_url = input("Paste the redirected URL (or query string) from browser: ").strip()
        if not raw_input_url:
            print("Input cannot be empty. Please paste the redirected URL.")
            continue

        try:
            validation_result = validate_oauth_callback(raw_input_url, expected_state)
        except ValueError as err:
            err_msg = str(err)
            prefix = "[SECURITY ALERT]" if "CSRF" in err_msg else "[ERROR]"
            print(f"\n{prefix} {err_msg}")
            retry = input("Try pasting again? (y/n) [default: y]: ").strip().lower()
            if retry == "n":
                return False
            continue

        if validation_result["status"] == "error":
            print(f"\n[ERROR] Zoho returned authorization error: {validation_result['error']}")
            return False

        if exchange_attempted:
            print("\n[SECURITY ALERT] Authorization code exchange already attempted for this session.")
            return False

        exchange_attempted = True
        print("\n[INFO] CSRF state validated successfully.")
        success, _ = exchange_code_for_tokens(
            code=validation_result["code"],
            client_id=client_id,
            client_secret=client_secret,
            redirect_uri=redirect_uri,
            accounts_domain=accounts_domain,
            output_file=output_file,
            scope=validation_result["scope"],
            expected_redirect_uri=expected_redirect_uri,
        )
        return success


def run_local_server_flow(auth_url, state_holder):
    """
    Handles OAuth exchange via local HTTP server on 127.0.0.1:3005.
    """
    try:
        httpd = HTTPServer((BIND_HOST, BIND_PORT), None)
    except OSError as e:
        print(f"\n[FATAL ERROR] Failed to bind to {BIND_HOST}:{BIND_PORT}: {e}")
        print("Please ensure port 3005 is not currently occupied by another service.")
        return False

    handler_class = create_handler(state_holder, httpd)
    httpd.RequestHandlerClass = handler_class

    print(f"\n[+] Local callback server listening strictly on {BIND_HOST}:{BIND_PORT}...")
    print("[+] Waiting for authorization callback...")
    print("\nOpening your default browser for authorization...")
    print("If your browser does not open automatically, visit this URL:\n")
    print(auth_url)
    print("\n" + "-" * 68)

    try:
        webbrowser.open(auth_url)
    except Exception:
        pass

    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\n[INFO] Operation cancelled by user. Shutting down server...")
    finally:
        httpd.server_close()
        print("[INFO] Local callback server stopped and port 3005 released.")

    return state_holder.success


def main():
    parser = argparse.ArgumentParser(description="Secure Zoho OAuth 2.0 Token Exchange Utility")
    parser.add_argument("--domain", help="Zoho Accounts domain (e.g., accounts.zoho.in or accounts.zoho.com)")
    parser.add_argument("--redirect-uri", help="Zoho Authorized Redirect URI (e.g., https://app.xchangehub.in or http://localhost:3005/oauth/callback)")
    parser.add_argument("--client-id", help="Zoho OAuth Client ID")
    parser.add_argument("--scopes", help="Zoho OAuth Scopes (comma or space separated)")
    parser.add_argument("--output", default="zoho_tokens.json", help="Path to save tokens JSON [default: zoho_tokens.json]")
    args = parser.parse_args()

    print("=" * 68)
    print("      ZOHO OAUTH 2.0 SECURE TOKEN EXCHANGE UTILITY                  ")
    print("=" * 68)
    print("Security Policy:")
    print(" - Redirect URI must match the exact Authorized Redirect URI in Zoho.")
    print(" - State parameter generated cryptographically for CSRF prevention.")
    print(" - Tokens and secrets will NOT be logged or echoed in console.")
    print("=" * 68)

    # 1. Accounts Domain
    accounts_domain = args.domain
    if not accounts_domain:
        default_domain = "accounts.zoho.in"
        prompt_val = input(f"\nEnter Zoho Accounts Domain [default: {default_domain}]: ").strip()
        accounts_domain = prompt_val if prompt_val else default_domain

    accounts_domain = accounts_domain.replace("https://", "").replace("http://", "").strip("/")

    # 2. Redirect URI
    redirect_uri = args.redirect_uri
    if not redirect_uri:
        default_uri = DEFAULT_REMOTE_REDIRECT_URI
        prompt_uri = input(f"Enter Zoho Authorized Redirect URI [default: {default_uri}]: ").strip()
        redirect_uri = prompt_uri if prompt_uri else default_uri

    # 3. Client ID
    client_id = args.client_id
    if not client_id:
        while True:
            client_id = input("Enter Zoho Client ID: ").strip()
            if client_id:
                break
            print("Client ID cannot be empty.")

    # 4. Client Secret (securely entered via getpass, never echoed)
    while True:
        client_secret = getpass.getpass("Enter Zoho Client Secret (hidden, typing will not show): ").strip()
        if client_secret:
            break
        print("Client Secret cannot be empty.")

    # 5. Scopes
    scopes = args.scopes
    if not scopes:
        default_scope = "ZohoMail.messages.ALL"
        prompt_scope = input(f"Enter Zoho Scopes [default: {default_scope}]: ").strip()
        scopes = prompt_scope if prompt_scope else default_scope

    scopes_formatted = scopes.replace(" ", ",")
    output_file = args.output

    # 6. Generate cryptographic CSRF state
    oauth_state_value = secrets.token_urlsafe(32)

    # 7. Build authorization URL and capture exact redirect_uri for token exchange verification
    auth_url, auth_redirect_uri = build_authorization_url(
        accounts_domain=accounts_domain,
        client_id=client_id,
        redirect_uri=redirect_uri,
        scopes_formatted=scopes_formatted,
        state=oauth_state_value,
    )

    # Determine flow:
    # If redirect_uri is localhost on port 3005 with /oauth/callback, use automated local server.
    # Otherwise (e.g., https://app.xchangehub.in), use interactive browser URL redirect flow.
    is_local_server_uri = (
        "localhost:3005" in auth_redirect_uri or "127.0.0.1:3005" in auth_redirect_uri
    ) and auth_redirect_uri.endswith("/oauth/callback")

    if is_local_server_uri:
        state_holder = OAuthState(
            expected_state=oauth_state_value,
            client_id=client_id,
            client_secret=client_secret,
            redirect_uri=auth_redirect_uri,
            accounts_domain=accounts_domain,
            output_file=output_file,
            expected_redirect_uri=auth_redirect_uri,
        )
        success = run_local_server_flow(auth_url, state_holder)
    else:
        success = run_interactive_paste_flow(
            auth_url=auth_url,
            expected_state=oauth_state_value,
            client_id=client_id,
            client_secret=client_secret,
            redirect_uri=auth_redirect_uri,
            accounts_domain=accounts_domain,
            output_file=output_file,
            expected_redirect_uri=auth_redirect_uri,
        )

    if success:
        print("\n>>> OAuth flow completed successfully! <<<")
        sys.exit(0)
    else:
        print("\n>>> OAuth flow ended with an error or was cancelled. <<<")
        sys.exit(1)


if __name__ == "__main__":
    main()
