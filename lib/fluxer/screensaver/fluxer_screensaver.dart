// FluxerPlayer: qué salvapantallas sale. El de Moonfin es uno más; para añadir
// otro: un valor nuevo aquí, su nombre y su widget.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../preference/user_preferences.dart';
import '../fluxer_strings.dart';
import 'fluxer_digital_clock.dart';
import 'fluxer_screensaver_videos.dart';
import 'fluxer_video_screensaver.dart';

enum FluxerScreensaver {
  moonfin,
  digitalClock,
  videos;

  static final preference = EnumPreference<FluxerScreensaver>(
    key: 'pref_screensaver_fluxer_style',
    defaultValue: FluxerScreensaver.moonfin,
    values: FluxerScreensaver.values,
  );

  /// Los vídeos necesitan el reproductor: en la web no está.
  static const supportsVideos = !kIsWeb;

  /// Los vídeos, solo si hay alguno en el Hub.
  static List<FluxerScreensaver> get available => [
        moonfin,
        digitalClock,
        if (supportsVideos && FluxerScreensaverVideos.categories.isNotEmpty) videos,
      ];

  /// El elegido o, si ya no puede salir, el de Moonfin.
  static FluxerScreensaver chosen(T Function<T>(Preference<T>) get) {
    final value = get(preference);
    return available.contains(value) ? value : moonfin;
  }

  String label(FluxerStrings s) => switch (this) {
        moonfin => 'Moonfin',
        digitalClock => s.screensaverDigitalClock,
        videos => s.screensaverVideos,
      };

  /// El elegido, con los ajustes que dé [get]. Null con el de Moonfin, que lo
  /// dibuja su propio código.
  static Widget? current(T Function<T>(Preference<T>) get, {bool preview = false}) {
    final dimming = get(UserPreferences.screensaverDimming);
    switch (chosen(get)) {
      case moonfin:
        return null;
      case digitalClock:
        return FluxerDigitalClock(dimming: dimming, use24Hour: get(UserPreferences.use24HourClock));
      case videos:
        final video = FluxerScreensaverVideos.video(
          get(FluxerScreensaverVideos.categoryPreference),
          get(FluxerScreensaverVideos.videoPreference),
        );
        return video == null
            ? null
            : FluxerVideoScreensaver(videoId: video.youtubeId, dimming: dimming, preview: preview);
    }
  }
}
