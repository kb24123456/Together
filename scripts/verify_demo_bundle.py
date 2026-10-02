#!/usr/bin/env python3
"""Fail closed before installing the independently signed screenshot app."""
import argparse
import datetime
import plistlib
import subprocess
from pathlib import Path


def read_plist(path):
    return plistlib.loads(path.read_bytes())


def require(condition, message):
    if not condition:
        raise ValueError(message)


def inspect_bundle(path, bundle_id, package_type):
    info = read_plist(path / "Info.plist")
    require(info["CFBundleIdentifier"] == bundle_id, "Refusing a non-demo bundle")
    require(info["CFBundleDisplayName"] == "一二·演示", "Unexpected display name")
    require(info["CFBundlePackageType"] == package_type, "Incorrect package type")
    require((path / info["CFBundleExecutable"]).is_file(), "Missing executable")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", str(path)], check=True)
    signed = plistlib.loads(subprocess.check_output(
        ["codesign", "-d", "--entitlements", ":-", str(path)], stderr=subprocess.DEVNULL
    ))
    profile = plistlib.loads(subprocess.check_output(
        ["security", "cms", "-D", "-i", str(path / "embedded.mobileprovision")],
        stderr=subprocess.DEVNULL
    ))
    require(profile["ExpirationDate"] > datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None), "Expired profile")
    expected_group = ["group.com.pigdog.together.demo"]
    for entitlements in (signed, profile["Entitlements"]):
        require(entitlements["application-identifier"] == "N2ZJ3W3FFD." + bundle_id, "Incorrect signing identity")
        require(entitlements["com.apple.security.application-groups"] == expected_group, "Unsafe App Group")
        require(not any("icloud" in key or "ubiquity" in key for key in entitlements), "Unexpected iCloud access")
        require("aps-environment" not in entitlements, "Unexpected APNs access")
        require("com.apple.developer.associated-domains" not in entitlements, "Unexpected associated domains")
    print(f"Verified {bundle_id} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), isolated App Group and no CloudKit/APNs entitlement")
    return info, profile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--device", help="Optionally require this device UDID in both profiles")
    args = parser.parse_args()
    app, app_profile = inspect_bundle(args.app, "com.pigdog.Together.demo", "APPL")
    widget, widget_profile = inspect_bundle(
        args.app / "PlugIns/TogetherWidget.appex", "com.pigdog.Together.demo.widget", "XPC!"
    )
    require(app["CFBundleVersion"] == widget["CFBundleVersion"], "Mismatched build versions")
    require(app["CFBundleShortVersionString"] == widget["CFBundleShortVersionString"], "Mismatched versions")
    schemes = [scheme for item in app["CFBundleURLTypes"] for scheme in item["CFBundleURLSchemes"]]
    require(schemes == ["together-demo"], "Demo must not claim production deep links")
    require("remote-notification" not in app.get("UIBackgroundModes", []), "Unexpected remote notification mode")
    if args.device:
        require(args.device in app_profile["ProvisionedDevices"], "Device missing from app profile")
        require(args.device in widget_profile["ProvisionedDevices"], "Device missing from widget profile")
    print("Safe to install alongside production; checks passed.")


if __name__ == "__main__":
    main()
