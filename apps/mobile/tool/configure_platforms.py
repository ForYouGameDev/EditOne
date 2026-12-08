#!/usr/bin/env python3
"""Patches the android/ and ios/ folders that `flutter create` generates.

Run from the project root, after `flutter create --platforms=android,ios .`:

    python3 tool/configure_platforms.py

It sets Android minSdk 24, adds the permissions the app needs, sets the iOS
deployment target and adds the photo-library usage strings. Every patch prints
what it did; if a pattern is not found it prints WARN (and exits 1 at the end),
because Flutter's templates change between versions.
"""
import glob
import re
import sys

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
def min_sdk(text):
    out, n1 = re.subn(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 24", text)
    out, n2 = re.subn(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 24", out)
    if n1 + n2:
        return out
    if re.search(r"minSdk(Version)?\s*=?\s*24\b", text):
        return text
    return None


for gradle in glob.glob("android/app/build.gradle*"):
    patch(gradle, min_sdk, "Android minSdk 24")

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
