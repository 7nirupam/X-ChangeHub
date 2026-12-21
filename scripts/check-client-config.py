"""Fail if an allowed client configuration line changes, even at the same line number."""
from hashlib import sha256
from pathlib import Path

expected = {
    "android/app/google-services.json:gcp-api-key:24": "f14a6dfb8881ae4237f7ef7eedc06913d225d81dbd4ce4444c30138f8cedf084",
    "android/app/google-services.json:gcp-api-key:60": "f14a6dfb8881ae4237f7ef7eedc06913d225d81dbd4ce4444c30138f8cedf084",
    "lib/firebase_options.dart:gcp-api-key:44": "e66663db1ed4655fab06ab3105fd2b6d506858674a3338d55acb540383f19921",
    "lib/firebase_options.dart:gcp-api-key:55": "a23d6951b31264b6959b37d151482229d72a6109fc11182ae374739d7369e7bc",
    "lib/firebase_options.dart:gcp-api-key:64": "fc349f42731e379647ac80c47d404fd87d4343ad00c10876333a62ad2b3035dd",
    "lib/firebase_options.dart:gcp-api-key:74": "fc349f42731e379647ac80c47d404fd87d4343ad00c10876333a62ad2b3035dd",
    "lib/firebase_options.dart:gcp-api-key:84": "e66663db1ed4655fab06ab3105fd2b6d506858674a3338d55acb540383f19921",
    "lib/services/diagnostics.dart:generic-api-key:9": "3719a92b7251d694ecf8adda8a234ebc9d9825f1e37e2cdfb8f15837166f5151",
}
entries = [s for s in Path(".gitleaksignore").read_text().splitlines() if s and not s.startswith("#")]
if sorted(entries) != sorted(expected):
    raise SystemExit("Review new secret scan exclusions")
for entry, digest in expected.items():
    file, rule, number = entry.split(":")
    value = Path(file).read_bytes().splitlines()[int(number) - 1].strip()
    if sha256(value).hexdigest() != digest:
        raise SystemExit(f"Review changed client configuration at {file}:{number}")
