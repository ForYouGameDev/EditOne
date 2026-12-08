#!/usr/bin/env python3
"""Patches the android/ and ios/ folders that `flutter create` generates.

Run from the project root, after `flutter create --platforms=android,ios .`:

    python3 tool/configure_platforms.py [--android-only]

It sets Android minSdk 25 and compile/target SDK 36, adds the permissions the app needs, sets the
app name (ClipperCut) on Android and iOS, sets the iOS deployment target and adds the photo-library
usage strings. Every patch prints
what it did; if a pattern is not found it prints WARN (and exits 1 at the end),
because Flutter's templates change between versions.
"""
import glob
import os
import re
import sys

ANDROID_ONLY = "--android-only" in sys.argv
APP_NAME = "ClipperCut"
MIN_SDK = 25
TARGET_SDK = 36  # also used as compileSdk

failed = False


def patch(path, fn, label):
    global failed
    try:
        text = open(path, encoding="utf-8").read()
    except FileNotFoundError:
        print(f"WARN  {label}: {path} not found")
        failed = True
        return
    new = fn(text)
    if new is None:
        print(f"WARN  {label}: pattern not found in {path}")
        failed = True
    elif new == text:
        print(f"ok    {label}: already patched")
    else:
        open(path, "w", encoding="utf-8").write(new)
        print(f"ok    {label}")


# ---------------------------------------------------------------- Android
def sdk_levels(text):
    out = text
    changed = False
    for key, value in (("minSdk", MIN_SDK), ("compileSdk", TARGET_SDK), ("targetSdk", TARGET_SDK)):
        # Kotlin DSL: minSdk = flutter.minSdkVersion   Groovy: minSdkVersion flutter.minSdkVersion
        out, n1 = re.subn(rf"\b{key}\s*=\s*[^\n]+", f"{key} = {value}", out)
        out, n2 = re.subn(rf"\b{key}Version\s+[^\n]+", f"{key}Version {value}", out)
        changed = changed or bool(n1 + n2)
    return out if changed else None


for gradle in glob.glob("android/app/build.gradle*"):
    patch(gradle, sdk_levels, f"Android minSdk {MIN_SDK}, compile/target {TARGET_SDK}")

PERMS = """    <uses-permission android:name="android.permission.READ_MEDIA_VIDEO"/>
    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>
"""


def manifest(text):
    out = text
    if "READ_MEDIA_VIDEO" not in out:
        i = out.find("<application")
        if i < 0:
            return None
        out = out[:i] + PERMS + "    " + out[i:]
    # launcher name shown under the icon
    out, n = re.subn(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', out, count=1)
    return out if n else None


patch("android/app/src/main/AndroidManifest.xml", manifest, "Android permissions")

if not ANDROID_ONLY:
    # -------------------------------------------------------------------- iOS
    IOS_VERSION = "14.0"


    def podfile(text):
        out, n = re.subn(r"^#?\s*platform :ios, '[^']*'", f"platform :ios, '{IOS_VERSION}'", text, flags=re.M)
        return out if n else f"platform :ios, '{IOS_VERSION}'\n" + text


    if os.path.exists("ios/Podfile"):
        patch("ios/Podfile", podfile, "iOS deployment target (Podfile)")
    else:
        # Newer Flutter only creates the Podfile during the real build, so there is nothing to patch yet.
        print("skip  iOS Podfile: not generated yet (Flutter creates it during the build)")


    def xcodeproj(text):
        out = text
        out, n = re.subn(
            r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;", f"IPHONEOS_DEPLOYMENT_TARGET = {IOS_VERSION};", out
        )
        # Allow unsigned CI builds: disable automatic signing requirements.
        # Without this, `flutter build ios --no-codesign` fails on recent Xcode
        # with "Building a deployable iOS app requires a selected Development Team".
        if "CODE_SIGNING_ALLOWED = NO" not in out:
            out, n2 = re.subn(
                r"(buildSettings = \{)",
                r"\1\n\t\t\t\tCODE_SIGNING_ALLOWED = NO;\n\t\t\t\tCODE_SIGNING_REQUIRED = NO;",
                out,
            )
            n = n or n2
        # Prefer an empty team over none so Xcode does not error on device builds.
        if "DEVELOPMENT_TEAM" not in out:
            out, n3 = re.subn(
                r"(buildSettings = \{)",
                r'\1\n\t\t\t\tDEVELOPMENT_TEAM = "";',
                out,
            )
            n = n or n3
        return out if n else None


    patch("ios/Runner.xcodeproj/project.pbxproj", xcodeproj, "iOS deployment target + unsigned build settings")

    PLIST = f"""\t<key>NSPhotoLibraryUsageDescription</key>
\t<string>{APP_NAME} needs access to your videos and photos so you can edit them.</string>
\t<key>NSPhotoLibraryAddUsageDescription</key>
\t<string>{APP_NAME} saves your exported videos to your photo library.</string>
"""


    def plist(text):
        out = text
        if "NSPhotoLibraryUsageDescription" not in out:
            i = out.rfind("</dict>")
            if i < 0:
                return None
            out = out[:i] + PLIST + out[i:]
        # home-screen name
        for key in ("CFBundleDisplayName", "CFBundleName"):
            out = re.sub(
                rf"(<key>{key}</key>\s*<string>)[^<]*(</string>)", rf"\g<1>{APP_NAME}\g<2>", out
            )
        return out


    patch("ios/Runner/Info.plist", plist, "iOS photo permissions")


sys.exit(1 if failed else 0)
