"""Compare release Android resources with the Dart production configuration."""
import argparse
import re
import subprocess
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("apk")
parser.add_argument("--aapt2", default="aapt2")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
source = (root / "lib/firebase_options.dart").read_text()
android = source.split("const FirebaseOptions android =", 1)[1].split(");", 1)[0]
options = dict(re.findall(r"(\w+):\s*'([^']+)'", android))
dump = subprocess.check_output([args.aapt2, "dump", "resources", args.apk], text=True)
values = dict(re.findall(r'resource 0x[\da-f]+ string/(\w+)\s+\(\) "([^"]+)"', dump))
fields = {
    "apiKey": "google_api_key",
    "appId": "google_app_id",
    "projectId": "project_id",
    "messagingSenderId": "gcm_defaultSenderId",
    "databaseURL": "firebase_database_url",
    "storageBucket": "google_storage_bucket",
}
invalid = [name for field, name in fields.items()
           if not options.get(field) or values.get(name) != options[field]]
if invalid:
    raise SystemExit("Missing or inconsistent resources: " + ", ".join(invalid))
print("PASS all six Android Firebase resources match the Flutter configuration")
