import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/fluxer/update/fluxer_auto_install.dart';

bool _allowed(
  FluxerInstallMoment moment, {
  bool enabled = true,
  bool busy = false,
  String route = '/home',
  bool foreground = true,
  bool touched = false,
  Duration idle = Duration.zero,
  bool silent = true,
}) => FluxerAutoInstall.allowed(
  moment,
  enabled: enabled,
  busy: busy,
  route: route,
  foreground: foreground,
  touched: touched,
  idle: idle,
  silent: silent,
);

void main() {
  const long = Duration(hours: 1);

  test('never with the setting off or with something playing', () {
    for (final moment in FluxerInstallMoment.values) {
      final foreground = moment != FluxerInstallMoment.background;
      expect(_allowed(moment, idle: long, foreground: foreground), isTrue);
      expect(_allowed(moment, idle: long, foreground: foreground, enabled: false), isFalse);
      expect(_allowed(moment, idle: long, foreground: foreground, busy: true), isFalse);
      expect(_allowed(moment, idle: long, foreground: foreground, route: '/player/video'), isFalse);
    }
  });

  test('on opening, only until the app is touched', () {
    expect(_allowed(FluxerInstallMoment.opening, touched: true), isFalse);
    expect(_allowed(FluxerInstallMoment.opening, route: '/'), isTrue);
    expect(_allowed(FluxerInstallMoment.opening, route: '/login'), isFalse);
  });

  test('when open, only after a while without use', () {
    expect(_allowed(FluxerInstallMoment.idle, idle: const Duration(minutes: 4)), isFalse);
    expect(_allowed(FluxerInstallMoment.idle, idle: FluxerAutoInstall.idleAfter), isTrue);
  });

  test('in the background, only if Android does not ask', () {
    expect(_allowed(FluxerInstallMoment.background, foreground: false, silent: false), isFalse);
    expect(_allowed(FluxerInstallMoment.background), isFalse);
  });
}
