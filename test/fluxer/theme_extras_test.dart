import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/theme/fluxer_decoration.dart';

void main() {
  test('los adornos nuevos del tema se leen, y el efecto solo basta', () {
    const url = 'https://hub.fluxer.video/api/player-images/x.webp';
    final d = FluxerDecoration.parse({
      'decorationAvatarFrame': url,
      'decorationFocus': url,
      'decorationMenuIcons': url,
      'decorationLogo': url,
      'decorationCursor': 'http://no-vale',
      'tapEffect': 'hearts',
    })!;
    expect([d.avatarFrame, d.focus, d.menuIcons, d.logo], everyElement(url));
    expect(d.cursor, isNull);
    expect(d.tapEffect, 'hearts');
    expect(d.urls, hasLength(4));
    expect(FluxerDecoration.parse({'tapEffect': 'confetti'})?.tapEffect, 'confetti');
    expect(FluxerDecoration.parse({'tapEffect': 'none'}), isNull);
  });
}
