#!/usr/bin/env python3
"""Patches the android/ and ios/ folders that `flutter create` generates.

Run from the project root, after `flutter create --platforms=android,ios .`:

    python3 tool/configure_platforms.py [--android-only]

It sets Android minSdk 25 and compile/target SDK 36, adds the permissions the app needs, sets the iOS
deployment target and adds the photo-library usage strings. Every patch prints
what it did; if a pattern is not found it prints WARN (and exits 1 at the end),
because Flutter's templates change between versions.
"""
import glob
import re
import sys

ANDROID_ONLY = "--android-only" in sys.argv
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
    if "READ_MEDIA_VIDEO" in text:
        return text
    i = text.find("<application")
    if i < 0:
        return None
    return text[:i] + PERMS + "    " + text[i:]


patch("android/app/src/main/AndroidManifest.xml", manifest, "Android permissions")

if not ANDROID_ONLY:
    # -------------------------------------------------------------------- iOS
    IOS_VERSION = "14.0"


    def podfile(text):
        out, n = re.subn(r"^#?\s*platform :ios, '[^']*'", f"platform :ios, '{IOS_VERSION}'", text, flags=re.M)
        return out if n else f"platform :ios, '{IOS_VERSION}'\n" + text


    patch("ios/Podfile", podfile, "iOS deployment target")

    PLIST = """\t<key>NSPhotoLibraryUsageDescription</key>
    \t<string>OpenCut needs access to your videos and photos so you can edit them.</string>
\t<key>NSPhotoLibraryAddUsageDescription</key>
\t<string>OpenCut saves your exported videos to your photo library.</string>
"""


    def plist(text):
        if "NSPhotoLibraryUsageDescription" in text:
            return text
        i = text.rfind("</dict>")
        if i < 0:
            return None
        return text[:i] + PLIST + text[i:]


    patch("ios/Runner/Info.plist", plist, "iOS photo permissions")


sys.exit(1 if failed else 0)
