"""Cold-start a signed build on a dedicated signed-out Android emulator.

Usage: python3 scripts/check-android-startup.py emulator-5560 path/to/app.apk
Installs as an update. Does not clear app storage or submit any credentials.
"""
import argparse
import os
import re
import subprocess
import time
from pathlib import Path
from xml.etree import ElementTree

parser = argparse.ArgumentParser()
parser.add_argument("serial")
parser.add_argument("apk", type=Path)
parser.add_argument("--production-package", action="store_true")
args = parser.parse_args()
if not re.fullmatch(r"emulator-\d+", args.serial):
    parser.error("Use a dedicated Android emulator")
sdk = os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT")
adb = str(Path(sdk) / "platform-tools/adb") if sdk else "adb"
package = "com.xchangehub.xchangehub"
if not args.production_package:
    package += ".localrelease"


def device(*command):
    return subprocess.check_output(
        [adb, "-s", args.serial, *command], timeout=90, text=True
    ).strip()


if device("shell", "getprop", "sys.boot_completed") != "1":
    raise SystemExit("Emulator has not booted")
if "Success" not in device("install", "-r", args.apk):
    raise SystemExit("APK installation failed")
for attempt in range(2):
    device("shell", "am", "force-stop", package)
    device("shell", "am", "start", "-W", "-n",
           package + "/com.xchangehub.xchangehub.MainActivity")
    for _ in range(8):
        time.sleep(1)
        raw = device("exec-out", "uiautomator", "dump", "/dev/tty")
        if "</hierarchy>" not in raw:
            continue
        root = ElementTree.fromstring(raw[raw.index("<hierarchy"):raw.index("</hierarchy>")+12])
        labels = [node.get(key, "") for node in root.iter("node")
                  if node.get("package") == package for key in ("content-desc", "text")]
        if any("start XChangeHub" in label for label in labels):
            raise SystemExit("Startup error screen detected")
        if any("Welcome Back!" in label for label in labels):
            break
    else:
        raise SystemExit("Sign-in screen did not appear")
    pid = device("shell", "pidof", package).split()[0]
    logs = device("logcat", "-d", "--pid=" + pid, "ComponentDiscovery:W", "*:S")
    if "Could not instantiate com.google.firebase" in logs:
        raise SystemExit("Firebase component discovery failed")
    print("PASS cold launch", attempt + 1, "reached sign-in")
