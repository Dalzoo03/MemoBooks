#!/usr/bin/env python3
"""Inspect a packaged iPhone + Watch archive. This does not submit or attest App Store Connect answers."""
import argparse
import json
import plistlib
import subprocess
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('archive', type=Path)
parser.add_argument('--require-signing', action='store_true')
args = parser.parse_args()

def read(path):
    with path.open('rb') as file:
        return plistlib.load(file)

def require(condition, message):
    if not condition:
        raise SystemExit('FAIL: ' + message)

apps = list((args.archive / 'Products/Applications').glob('*.app'))
require(len(apps) == 1, 'archive must contain one iPhone app')
phone = apps[0]
watches = list((phone / 'Watch').glob('*.app'))
require(len(watches) == 1, 'archive must embed one Watch app')
phone_info = read(phone / 'Info.plist')
results = []
for bundle in [phone, watches[0]]:
    info = read(bundle / 'Info.plist')
    require(info.get('ITSAppUsesNonExemptEncryption') is False, bundle.name + ': export setting must be a Boolean false')
    version = [info.get('CFBundleShortVersionString'), info.get('CFBundleVersion')]
    require(all(version) and version == [phone_info.get('CFBundleShortVersionString'), phone_info.get('CFBundleVersion')], 'phone/Watch versions must match')
    require((bundle / info['CFBundleExecutable']).is_file(), bundle.name + ': executable missing')
    require(info.get('CFBundleIcons', {}).get('CFBundlePrimaryIcon', {}).get('CFBundleIconName') == 'AppIcon', bundle.name + ': app icon metadata missing')
    require((bundle / 'Assets.car').is_file(), bundle.name + ': compiled assets missing')
    privacy = read(bundle / 'PrivacyInfo.xcprivacy')
    require(privacy.get('NSPrivacyTracking') is False and privacy.get('NSPrivacyCollectedDataTypes') == [], bundle.name + ': re-review privacy declaration')
    reasons = privacy.get('NSPrivacyAccessedAPITypes', [])
    require(any(item.get('NSPrivacyAccessedAPIType') == 'NSPrivacyAccessedAPICategoryUserDefaults' and 'CA92.1' in item.get('NSPrivacyAccessedAPITypeReasons', []) for item in reasons), bundle.name + ': UserDefaults reason missing')
    results.append({'bundle': info['CFBundleIdentifier'], 'version': version, 'platform': info.get('DTPlatformName'), 'privacy_manifest': True, 'app_icon': True, 'non_exempt_encryption': False})
require(all(phone_info.get(key) for key in ['NSMicrophoneUsageDescription', 'NSSpeechRecognitionUsageDescription']), 'phone permission descriptions missing')
watch_info = read(watches[0] / 'Info.plist')
require(watch_info.get('WKCompanionAppBundleIdentifier') == phone_info['CFBundleIdentifier'], 'Watch companion ID mismatch')
if args.require_signing:
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(phone)], check=True)
    require((phone / 'embedded.mobileprovision').is_file(), 'phone provisioning profile missing')
    require((watches[0] / 'embedded.mobileprovision').is_file(), 'Watch provisioning profile missing')
print(json.dumps({'archive': str(args.archive.resolve()), 'signature_verified': args.require_signing, 'bundles': results, 'store_submission_verified': False}, ensure_ascii=False, indent=2))
