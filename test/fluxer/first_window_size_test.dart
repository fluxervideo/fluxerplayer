import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/platforms/fluxer_window.dart';

void main() {
  test('grande si cabe y nunca más que la pantalla', () {
    expect(fluxerFirstWindowSize(const [Rect.fromLTWH(0, 0, 1920, 1040)]), const Size(1440, 900));
    expect(fluxerFirstWindowSize(const []), const Size(1440, 900));
    // Portátil Full HD con la escala al 150 %.
    final small = fluxerFirstWindowSize(const [Rect.fromLTWH(0, 0, 1280, 680)]);
    expect(small.width, lessThan(1280));
    expect(small.height, lessThan(680));
    expect(fluxerFirstWindowSize(const [Rect.fromLTWH(0, 0, 820, 510)]), const Size(800, 500));
  });
}
