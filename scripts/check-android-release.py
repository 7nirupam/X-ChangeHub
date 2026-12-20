"""Offline checks for a signed ARM64 APK. Production package checks are the default."""
import argparse
import re
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

cli = argparse.ArgumentParser()
cli.add_argument('apk', type=Path)
cli.add_argument('--tools', type=Path, required=True)
cli.add_argument('--local-release', action='store_true')
cli.add_argument('--previous', type=Path)
args = cli.parse_args()

def require(ok, message):
    if not ok:
        raise SystemExit(message)

def run(tool, *argv):
    return subprocess.check_output([args.tools / tool, *argv], text=True)

def certificate(apk):
    output = run('apksigner', 'verify', '--print-certs', apk)
    return re.findall(r'certificate SHA-256 digest: ([a-f0-9]+)', output)

signers = certificate(args.apk)
require(len(signers) == 1, 'Unexpected signer count')
if args.previous:
    require(signers == certificate(args.previous), 'Signing identity changed')
package = 'com.xchangehub.xchangehub' + ('.localrelease' if args.local_release else '')
metadata = run('aapt', 'dump', 'badging', args.apk)
require("package: name='" + package + "'" in metadata, 'Incorrect package')
require('application-debuggable' not in metadata, 'Debuggable APK')
require("native-code: 'arm64-v8a'" in metadata, 'Unexpected ABI')
run('zipalign', '-c', '4', args.apk)
subprocess.run([sys.executable, Path(__file__).with_name('check-android-firebase.py'), '--aapt2', args.tools / 'aapt2', args.apk], check=True)
with zipfile.ZipFile(args.apk) as archive:
    require(archive.testzip() is None, 'Corrupt APK')
    binary = archive.read('lib/arm64-v8a/libapp.so')
    for text in [b'Test Premium and video', b'Explore test app', b'Admin test checkout']:
        require(text not in binary, 'Unexpected test entry point')
    libraries = [n for n in archive.namelist() if n.startswith('lib/') and n.endswith('.so')]
    for name in libraries:
        data = archive.read(name)
        require(data[:6] == b'\x7fELF\x02\x01', 'Unexpected ELF type')
        offset = struct.unpack_from('<Q', data, 32)[0]
        size, count = struct.unpack_from('<HH', data, 54)
        for pos in range(offset, offset + size * count, size):
            if struct.unpack_from('<I', data, pos)[0] == 1:
                require(struct.unpack_from('<Q', data, pos + 48)[0] >= 16384, 'Check ELF alignment of ' + name)
print('PASS', package, len(libraries), 'libraries, signature, alignment, integrity and test label checks')
