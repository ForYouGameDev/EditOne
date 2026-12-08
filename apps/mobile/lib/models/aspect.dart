/// Canvas aspect ratios (CapCut "Aspect ratio" tool).
enum AspectOption { original, r16x9, r9x16, r1x1, r4x5, r4x3, r21x9 }

extension AspectInfo on AspectOption {
  String get label => switch (this) {
        AspectOption.original => 'Original',
        AspectOption.r16x9 => '16:9',
        AspectOption.r9x16 => '9:16',
        AspectOption.r1x1 => '1:1',
        AspectOption.r4x5 => '4:5',
        AspectOption.r4x3 => '4:3',
        AspectOption.r21x9 => '21:9',
      };

  /// width / height, or null for "original" (use the first clip's ratio).
  double? get ratio => switch (this) {
        AspectOption.original => null,
        AspectOption.r16x9 => 16 / 9,
        AspectOption.r9x16 => 9 / 16,
        AspectOption.r1x1 => 1,
        AspectOption.r4x5 => 4 / 5,
        AspectOption.r4x3 => 4 / 3,
        AspectOption.r21x9 => 21 / 9,
      };
}
