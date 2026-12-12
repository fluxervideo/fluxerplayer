// FluxerPlayer: «Resumen» del menú de «Logros». De momento, solo el aviso de
// que llegará.

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../ui/widgets/navigation_layout.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';

class FluxerAchievementsScreen extends StatelessWidget {
  const FluxerAchievementsScreen({super.key});

  static const route = '/fluxer/achievements';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColorScheme.background,
      body: NavigationLayout(
        activeRoute: route,
        showBackButton: PlatformDetection.useMobileUi,
        child: Center(
          child: Text(
            FluxerStrings.of(context).sagaComingSoon(null),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}
