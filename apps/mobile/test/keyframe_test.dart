import 'package:clippercut/models/keyframe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('KeyframeTrack.valueAt', () {
    test('empty returns fallback', () {
      const t = KeyframeTrack(property: KeyProp.opacity);
      expect(t.valueAt(500, fallback: 0.8), 0.8);
    });

    test('single keyframe holds value', () {
      final t = KeyframeTrack(
        property: KeyProp.opacity,
        keyframes: const [
          Keyframe(id: 'k1', timeMs: 1000, value: 0.5),
        ],
      );
      expect(t.valueAt(0), 0.5);
      expect(t.valueAt(2000), 0.5);
    });

    test('linear interpolation midpoint', () {
      final t = KeyframeTrack(
        property: KeyProp.opacity,
        keyframes: const [
          Keyframe(id: 'k1', timeMs: 0, value: 0.0),
          Keyframe(id: 'k2', timeMs: 1000, value: 1.0),
        ],
      );
      expect(t.valueAt(500), closeTo(0.5, 0.001));
      expect(t.valueAt(0), 0.0);
      expect(t.valueAt(1000), 1.0);
    });

    test('hold stays at first until next', () {
      final t = KeyframeTrack(
        property: KeyProp.opacity,
        keyframes: const [
          Keyframe(id: 'k1', timeMs: 0, value: 0.2, interpolation: Interpolation.hold),
          Keyframe(id: 'k2', timeMs: 1000, value: 0.9),
        ],
      );
      expect(t.valueAt(100), 0.2);
      expect(t.valueAt(999), 0.2);
    });
  });
}
