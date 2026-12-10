"""Verify and package device binaries; no signing credentials are required."""
from pathlib import Path
import plistlib
import shutil
import subprocess

app = Path('build/Build/Products/Release-iphoneos/WatchMood.app')
watch = app / 'Watch/WatchMoodWatch.app'
assert watch.is_dir(), 'Embedded watchOS app is missing'
with (app / 'Info.plist').open('rb') as f:
    phone_info = plistlib.load(f)
with (watch / 'Info.plist').open('rb') as f:
    watch_info = plistlib.load(f)
assert watch_info['WKCompanionAppBundleIdentifier'] == phone_info['CFBundleIdentifier']
assert watch_info.get('WKApplication'), 'Expected modern watchOS application'
assert watch_info['CFBundleSupportedPlatforms'] == ['WatchOS']
assert phone_info['CFBundleSupportedPlatforms'] == ['iPhoneOS']
for bundle, info in [(app, phone_info), (watch, watch_info)]:
    assert info.get('NSHealthShareUsageDescription'), 'Health privacy description is missing'
    assert (bundle / info['CFBundleExecutable']).is_file(), 'Executable missing'
    print(bundle, info['CFBundleIdentifier'])
payload = Path('package/Payload')
payload.mkdir(parents=True, exist_ok=True)
shutil.copytree(app, payload / app.name, dirs_exist_ok=True)
subprocess.run(['/usr/bin/zip', '-qry', '../WatchMood-unsigned.ipa', 'Payload'], cwd='package', check=True)
assert Path('WatchMood-unsigned.ipa').is_file()
print('Unsigned IPA created; both apps still require valid signing and profiles.')
