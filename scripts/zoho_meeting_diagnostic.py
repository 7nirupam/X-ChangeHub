#!/usr/bin/env python3
"""
Zoho Meeting API v2 Connectivity Diagnostic Utility
---------------------------------------------------
Read-only diagnostic tool for verifying Zoho OAuth refresh-token exchange and
Zoho Meeting Get User Details API (`GET /api/v2/user.json`).

Security guarantees:
- Reads `refresh_token` from `zoho_tokens.json` without modifying it.
- Prompts securely in the local terminal for Client ID, Client Secret (`getpass`),
  and `X-ZSOURCE` organization name (or reads `ZOHO_CLIENT_ID`, `ZOHO_CLIENT_SECRET`,
  `ZOHO_X_ZSOURCE` from environment variables).
- Never embeds credentials in source code and writes NO new credential files.
- Never prints or logs refresh tokens, access tokens, client secrets, emails,
  or personal/PII fields.
"""

import argparse
import getpass
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_TOKENS_PATH = os.path.join(REPO_ROOT, "zoho_tokens.json")

REGIONAL_DOMAIN_MAP = {
    "in": ("accounts.zoho.in", "meeting.zoho.in"),
    "com": ("accounts.zoho.com", "meeting.zoho.com"),
    "eu": ("accounts.zoho.eu", "meeting.zoho.eu"),
    "com.au": ("accounts.zoho.com.au", "meeting.zoho.com.au"),
    "jp": ("accounts.zoho.jp", "meeting.zoho.jp"),
    "sa": ("accounts.zoho.sa", "meeting.zoho.sa"),
    "ca": ("accounts.zohocloud.ca", "meeting.zohocloud.ca"),
}

SAFE_STATUS_FIELDS = (
    "isAdmin",
    "status",
    "orgStatus",
    "accountStatus",
    "userStatus",
    "licenseType",
    "plan",
    "planName",
    "edition",
    "role",
    "timeZone",
    "country",
)


def resolve_zoho_domains(api_domain=None, override_accounts=None, override_meeting=None):
    """
    Determines the Zoho Accounts and Meeting API domains from `api_domain`
    (defaulting to India DC: accounts.zoho.in / meeting.zoho.in).
    """
    accounts_domain = "accounts.zoho.in"
    meeting_domain = "meeting.zoho.in"

    if api_domain:
        host = urllib.parse.urlparse(api_domain).netloc or api_domain
        host = host.strip().lower().rstrip("/")
        for suffix, domains in REGIONAL_DOMAIN_MAP.items():
            if host.endswith(f".{suffix}"):
                accounts_domain, meeting_domain = domains
                break

    if override_accounts:
        accounts_domain = (
            override_accounts.replace("https://", "").replace("http://", "").strip("/")
        )
    if override_meeting:
        meeting_domain = (
            override_meeting.replace("https://", "").replace("http://", "").strip("/")
        )

    return accounts_domain, meeting_domain


def load_refresh_token_metadata(tokens_path):
    """
    Securely reads `refresh_token` and non-secret routing metadata (`api_domain`,
    `scope`) from `zoho_tokens.json` without modifying the file.
    """
    abs_path = os.path.abspath(tokens_path)
    if not os.path.isfile(abs_path):
        raise FileNotFoundError(f"Token file not found at: {abs_path}")

    with open(abs_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    if not isinstance(data, dict):
        raise ValueError("Invalid token file format: expected JSON object.")

    refresh_token = data.get("refresh_token")
    if not isinstance(refresh_token, str) or not refresh_token.strip():
        raise ValueError("Token file does not contain a valid non-empty refresh_token.")

    return {
        "refresh_token": refresh_token.strip(),
        "api_domain": data.get("api_domain"),
        "scope": data.get("scope"),
    }


def exchange_refresh_token(accounts_domain, client_id, client_secret, refresh_token):
    """
    Exchanges a Zoho refresh token for a fresh short-lived access token.
    Returns (access_token, api_domain, http_status).
    Never prints or includes secrets in raised errors.
    """
    token_url = f"https://{accounts_domain}/oauth/v2/token"
    payload = urllib.parse.urlencode({
        "refresh_token": refresh_token,
        "client_id": client_id,
        "client_secret": client_secret,
        "grant_type": "refresh_token",
    }).encode("utf-8")

    req = urllib.request.Request(
        token_url,
        data=payload,
        headers={
            "Content-Type": "application/x-www-form-urlencoded",
            "User-Agent": "XChangeHub-MeetingDiagnostic/1.0",
        },
        method="POST",
    )

    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            status_code = getattr(resp, "status", 200)
            body = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        err_code = f"HTTP {e.code}"
        try:
            err_json = json.loads(e.read().decode("utf-8", errors="replace"))
            if isinstance(err_json, dict) and err_json.get("error"):
                err_code = f"HTTP {e.code}: {err_json['error']}"
        except Exception:
            pass
        raise RuntimeError(f"Refresh token exchange failed ({err_code}).") from None
    except Exception as e:
        raise RuntimeError(f"Network error during token refresh: {type(e).__name__}") from None

    if not isinstance(body, dict) or body.get("error"):
        err_label = body.get("error", "unknown_error") if isinstance(body, dict) else "invalid_response"
        raise RuntimeError(f"Zoho token endpoint returned error: {err_label}")

    access_token = body.get("access_token")
    if not isinstance(access_token, str) or not access_token.strip():
        raise RuntimeError("Zoho token endpoint did not return a valid access_token.")

    return access_token.strip(), body.get("api_domain"), status_code


def sanitize_user_details_response(payload):
    """
    Extracts only non-sensitive diagnostic fields from Zoho Meeting `/api/v2/user.json`.
    Strips emails, display names, phone numbers, and tokens.
    """
    if not isinstance(payload, dict):
        raise ValueError("Unexpected Zoho Meeting API response format.")

    details = payload.get("userDetails") if isinstance(payload.get("userDetails"), dict) else payload

    result = {
        "zsoid": details.get("zsoid"),
        "zuid": details.get("zuid"),
        "redirectionServer": details.get("redirectionServer"),
        "account_status": {},
    }

    for field in SAFE_STATUS_FIELDS:
        if field in details and details[field] is not None:
            val = details[field]
            # Extra defense-in-depth: skip any string resembling an email address
            if isinstance(val, str) and "@" in val:
                continue
            result["account_status"][field] = val

    return result


def fetch_meeting_user_details(meeting_domain, access_token, x_zsource):
    """
    Calls Zoho Meeting `GET /api/v2/user.json` with required Authorization and
    X-ZSOURCE headers. Returns (http_status, sanitized_details).
    """
    if not x_zsource or not x_zsource.strip():
        raise ValueError("X-ZSOURCE organization name is required and must not be guessed.")

    url = f"https://{meeting_domain}/api/v2/user.json"
    req = urllib.request.Request(
        url,
        headers={
            "Authorization": f"Zoho-oauthtoken {access_token}",
            "X-ZSOURCE": x_zsource.strip(),
            "Accept": "application/json",
            "User-Agent": "XChangeHub-MeetingDiagnostic/1.0",
        },
        method="GET",
    )

    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            status_code = getattr(resp, "status", 200)
            body = json.loads(resp.read().decode("utf-8"))
            return status_code, sanitize_user_details_response(body)
    except urllib.error.HTTPError as e:
        err_msg = f"HTTP {e.code}"
        try:
            err_json = json.loads(e.read().decode("utf-8", errors="replace"))
            if isinstance(err_json, dict):
                code_str = err_json.get("code") or err_json.get("error") or err_json.get("message")
                if code_str and "@" not in str(code_str):
                    err_msg = f"HTTP {e.code}: {code_str}"
        except Exception:
            pass
        return e.code, {"error": err_msg}


def _resolve_input_or_env(cli_val, env_name, prompt_label, secret=False, non_interactive=False):
    if cli_val and cli_val.strip():
        return cli_val.strip()
    env_val = os.environ.get(env_name, "").strip()
    if env_val:
        return env_val
    if non_interactive or not sys.stdin.isatty():
        return None
    if secret:
        val = getpass.getpass(f"{prompt_label}: ").strip()
    else:
        val = input(f"{prompt_label}: ").strip()
    return val or None


def run_diagnostic(
    tokens_path=DEFAULT_TOKENS_PATH,
    client_id=None,
    client_secret=None,
    x_zsource=None,
    accounts_domain_override=None,
    meeting_domain_override=None,
    non_interactive=False,
):
    print("=" * 68)
    print("        ZOHO MEETING API v2 CONNECTIVITY DIAGNOSTIC                 ")
    print("=" * 68)

    # 1. Load refresh token securely from zoho_tokens.json (read-only)
    token_meta = load_refresh_token_metadata(tokens_path)
    accounts_domain, meeting_domain = resolve_zoho_domains(
        api_domain=token_meta.get("api_domain"),
        override_accounts=accounts_domain_override,
        override_meeting=meeting_domain_override,
    )
    print(f"[INFO] Loaded refresh token from: {os.path.abspath(tokens_path)} (read-only)")
    print(f"[INFO] Configured Accounts Domain: {accounts_domain}")
    print(f"[INFO] Initial Meeting API Domain: {meeting_domain}")

    # 2. Load credentials securely (CLI/Env or interactive terminal prompt)
    resolved_client_id = _resolve_input_or_env(
        client_id, "ZOHO_CLIENT_ID", "Enter Zoho Client ID", secret=False, non_interactive=non_interactive
    )
    resolved_client_secret = _resolve_input_or_env(
        client_secret,
        "ZOHO_CLIENT_SECRET",
        "Enter Zoho Client Secret (hidden)",
        secret=True,
        non_interactive=non_interactive,
    )
    resolved_x_zsource = _resolve_input_or_env(
        x_zsource,
        "ZOHO_X_ZSOURCE",
        "Enter Zoho Organization Name for X-ZSOURCE header",
        secret=False,
        non_interactive=non_interactive,
    )

    missing = []
    if not resolved_client_id:
        missing.append("Zoho Client ID (ZOHO_CLIENT_ID)")
    if not resolved_client_secret:
        missing.append("Zoho Client Secret (ZOHO_CLIENT_SECRET)")
    if not resolved_x_zsource:
        missing.append("X-ZSOURCE organization name (ZOHO_X_ZSOURCE)")

    if missing:
        print("\n[BLOCKED] Required configuration not provided (will not guess values):")
        for item in missing:
            print(f" - Missing: {item}")
        print("\nRun interactively in your local terminal to enter them securely.")
        return {
            "success": False,
            "blocked": True,
            "missing": missing,
            "accounts_domain": accounts_domain,
            "meeting_domain": meeting_domain,
        }

    # 3. Exchange refresh token for fresh access token (never logged)
    access_token, refreshed_api_domain, token_http_status = exchange_refresh_token(
        accounts_domain=accounts_domain,
        client_id=resolved_client_id,
        client_secret=resolved_client_secret,
        refresh_token=token_meta["refresh_token"],
    )
    print(f"[OK]   Token refresh succeeded (HTTP {token_http_status}); fresh access token acquired (hidden).")

    if refreshed_api_domain:
        _, updated_meeting_domain = resolve_zoho_domains(
            api_domain=refreshed_api_domain,
            override_meeting=meeting_domain_override,
        )
        meeting_domain = updated_meeting_domain
        print(f"[INFO] Resolved Meeting API Domain from DC: {meeting_domain}")

    # 4. Call Zoho Meeting GET /api/v2/user.json
    http_status, details = fetch_meeting_user_details(
        meeting_domain=meeting_domain,
        access_token=access_token,
        x_zsource=resolved_x_zsource,
    )

    if http_status != 200 or "error" in details:
        print(f"\n[FAIL] Zoho Meeting API call failed (HTTP {http_status}).")
        print(f"[INFO] API Domain: {meeting_domain}")
        if details.get("error"):
            print(f"[INFO] Error: {details['error']}")
        return {
            "success": False,
            "http_status": http_status,
            "api_domain": meeting_domain,
            "error": details.get("error"),
        }

    # Verify regional redirectionServer alignment if Zoho specifies a different server
    redirection_server = details.get("redirectionServer")
    final_meeting_domain = meeting_domain
    if isinstance(redirection_server, str) and redirection_server.strip():
        redir_host = (
            urllib.parse.urlparse(redirection_server).netloc
            or redirection_server.replace("https://", "").replace("http://", "").strip("/")
        )
        if redir_host and redir_host.lower() != meeting_domain.lower():
            print(f"[INFO] Zoho redirectionServer points to {redir_host}; re-verifying against {redir_host}...")
            redir_status, redir_details = fetch_meeting_user_details(
                meeting_domain=redir_host,
                access_token=access_token,
                x_zsource=resolved_x_zsource,
            )
            if redir_status == 200 and "error" not in redir_details:
                http_status = redir_status
                details = redir_details
                final_meeting_domain = redir_host

    print("\n" + "=" * 68)
    print("[SUCCESS] Zoho Meeting API v2 access verified!")
    print(f" - HTTP Status:        {http_status}")
    print(f" - API Domain:         https://{final_meeting_domain}")
    print(f" - zsoid:              {details.get('zsoid')}")
    print(f" - zuid:               {details.get('zuid')}")
    print(f" - redirectionServer:  {details.get('redirectionServer')}")
    print(f" - Account Status:     {json.dumps(details.get('account_status', {}))}")
    print("=" * 68)

    return {
        "success": True,
        "http_status": http_status,
        "api_domain": f"https://{final_meeting_domain}",
        "zsoid": details.get("zsoid"),
        "zuid": details.get("zuid"),
        "redirectionServer": details.get("redirectionServer"),
        "account_status": details.get("account_status", {}),
    }


def main():
    parser = argparse.ArgumentParser(
        description="Read-only diagnostic for Zoho Meeting API v2 connectivity (India DC)."
    )
    parser.add_argument(
        "--tokens",
        default=DEFAULT_TOKENS_PATH,
        help="Path to zoho_tokens.json [default: repo root zoho_tokens.json]",
    )
    parser.add_argument("--client-id", help="Zoho OAuth Client ID (or set ZOHO_CLIENT_ID)")
    parser.add_argument("--x-source", help="Zoho Organization Name for X-ZSOURCE header (or set ZOHO_X_ZSOURCE)")
    parser.add_argument("--accounts-domain", help="Override Zoho Accounts domain [default: accounts.zoho.in]")
    parser.add_argument("--meeting-domain", help="Override Zoho Meeting API domain [default: meeting.zoho.in]")
    parser.add_argument(
        "--non-interactive",
        action="store_true",
        help="Do not prompt for missing values; report missing configuration cleanly.",
    )
    args = parser.parse_args()

    try:
        report = run_diagnostic(
            tokens_path=args.tokens,
            client_id=args.client_id,
            x_zsource=args.x_source,
            accounts_domain_override=args.accounts_domain,
            meeting_domain_override=args.meeting_domain,
            non_interactive=args.non_interactive,
        )
    except Exception as exc:
        print(f"\n[ERROR] Diagnostic failed: {exc}")
        sys.exit(1)

    sys.exit(0 if report.get("success") else 1)


if __name__ == "__main__":
    main()
