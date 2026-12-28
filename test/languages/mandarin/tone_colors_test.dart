import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingua_srs/languages/mandarin/tone_colors.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every tone reads well on light and dark cards', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (max(x, y) + 0.05) / (min(x, y) + 0.05);
    }

    for (final seed in [Colors.indigo, Colors.teal]) {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
        );
        for (final surface in [scheme.surface, scheme.surfaceContainerHigh]) {
          for (final color in [
            ...ToneColors.mandarin,
            ...ToneColors.cantonese,
          ]) {
            final shown = brightness == Brightness.dark
                ? color.dark
                : color.light;
            expect(contrast(shown, surface), greaterThan(4.5));
          }
        }
      }
    }
  });
}
