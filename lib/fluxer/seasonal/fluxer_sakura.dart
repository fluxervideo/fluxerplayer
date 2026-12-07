// FluxerPlayer: el tamaño de los pétalos del efecto «Sakura», por aparato.

import 'package:jellyfin_preference/jellyfin_preference.dart';

abstract final class FluxerSakura {
  static const small = 'small';
  static const normal = 'normal';
  static const large = 'large';
  static const superLarge = 'super';
  static const ultraLarge = 'ultra';
  static const giant = 'giant';

  static final sizePreference = Preference<String>(key: 'fluxer_sakura_size', defaultValue: normal);

  static double scaleOf(String size) => switch (size) {
        small => 0.7,
        large => 1.5,
        superLarge => 2.2,
        ultraLarge => 3.0,
        giant => 6.0,
        _ => 1.0,
      };
}
