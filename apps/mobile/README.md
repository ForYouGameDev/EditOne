# ClipperCut (Flutter)

CapCut-style video editor for Android and iOS. Editing runs on-device with FFmpeg.

## What works in this first version

- Gallery picker with separate **Videos** and **Photos** sections (tap to select several; the number shows the order)
- Import videos and photos onto the timeline (tap **+** to add more)
- Separate **Effects layer** on the timeline: effects have their own blocks you can drag to move and resize by the edges (overlapping effects stack in rows)
- 15 effects (Trending / Classic). To add one, add a single `EffectDef` to `lib/effects/effect_registry.dart`
- Timeline with fixed centre playhead: drag to scrub, play/pause, undo/redo
- Tools: Split, Delete, Duplicate, Speed, Volume, Mute clip, Reverse, Opacity, Adjust
  (brightness/contrast/saturation), Filters, Video effects (fade in/out, blur, vignette,
  shake, grain), Aspect ratio, Extract audio
- Export sheet like CapCut: Video/GIF, resolution 480p-4K, fps 24-60, optical flow, bitrate
  5-100 Mbps, estimated size. Output is saved to the gallery.

Tools that are in the toolbar (copied from the PDF) but not built yet show "coming soon".
That includes everything marked with the AI sparkle: they need models or a cloud service.

## Known limits (v1)

- Preview shows brightness/contrast/saturation/opacity/Mono live. Effects, the other filters and
  Reverse show only in the exported file.
- Effect-layer blocks have live preview only for effects that define `preview` (Shake, Blur, Flash, Fade, Vignette, Mirror, Negative, B&W, Sepia); the rest show in the exported file. No trim handles on clips yet (use Split + Delete).
- One video track. No audio/text/sticker/overlay tracks yet.
- Projects are not saved to disk yet.
- "AI ultra HD" is only a Lanczos upscale + sharpen, not an AI model.
- **FFmpeg licence:** `ffmpeg_kit_flutter_new` ships FFmpeg builds, some variants are GPL.
  Check the variant and licence before publishing to a store.

## Logo

Logo files are in `assets/logo/` (`clippercut_logo.svg` full logo, `clippercut_icon.svg` icon). The
launcher icon sources are in `assets/icon/`. To change the design, edit `tool/generate_logo.py`
and run `python3 tool/generate_logo.py` (needs `pip install cairosvg fonttools`).

## Build

You need Flutter (stable). The `android/` and `ios/` folders are generated, not committed:

```sh
flutter create --platforms=android,ios --org com.foryougamedev --project-name clippercut .
python3 tool/configure_platforms.py
rm -f test/widget_test.dart      # counter demo that `flutter create` adds; it breaks analyze
flutter pub get
dart run flutter_launcher_icons  # app icon from assets/icon
flutter test
flutter run                      # on a connected device
flutter build apk --release      # Android APK
flutter build ios --release --no-codesign   # iOS, needs a Mac
```

The GitHub Action in `.github/workflows/mobile-build.yml` does all of this and uploads the APK as
an artifact (Actions tab > latest run > Artifacts). The iOS job produces an unsigned build;
installing on a real iPhone needs an Apple Developer account and signing.
