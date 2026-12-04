// FluxerPlayer: tema Fluxer, con los colores de la web de Fluxer (fondo casi
// negro índigo y violeta) y la disposición de Fluxer en cada tipo de aparato.

import 'package:flutter/material.dart';

import '../theme_spec.dart';

const _text = Color(0xFFF1F0FF);
const _violet = Color(0xFF7B6BFF);
const _indigo = Color(0xFF645FFF);
const _lilac = Color(0xFFA99BFF);

const fluxerThemeSpec = ThemeSpec(
  id: 'fluxer',
  displayName: 'Fluxer',
  description: 'Fluxer',
  author: 'Fluxer',
  colors: ThemeColorTokens(
    background: Color(0xFF030617),
    onBackground: _text,
    surface: Color(0xFF070914),
    onSurface: _text,
    surfaceVariant: Color(0xFF141634),
    scrim: Color(0xCC02030C),
    accent: _violet,
    onAccent: Colors.white,
    buttonNormal: Color(0xFF17193A),
    buttonFocused: _violet,
    buttonDisabled: Color(0xFF0E1026),
    buttonActive: _violet,
    onButtonNormal: _text,
    onButtonFocused: Colors.white,
    onButtonDisabled: Color(0xFF5C6078),
    inputBackground: Color(0xFF09090B),
    inputFocused: Color(0xFF11132A),
    inputBorder: Color(0xFF2A2C45),
    inputBorderFocused: Color(0xFF8B7CF8),
    rangeTrack: Color(0xFF24264A),
    rangeProgress: _violet,
    rangeThumb: _lilac,
    seekbarBuffered: Color(0x805F5A9E),
    badgeBackground: _indigo,
    onBadge: Colors.white,
    badgeUnplayed: _violet,
    badgeWatched: Color(0xFF22C55E),
    recordingActive: Color(0xFFEF4444),
    recordingScheduled: Color(0xFFF59E0B),
    error: Color(0xFFEF4444),
    card: Color(0xFF0B0D1C),
    accentSecondary: Color(0xFF8C52FF),
  ),
  borders: ThemeBorderTokens(
    cardBorder: BorderSide(color: Colors.transparent),
    chipBorder: BorderSide(color: Color(0x668C7CF8)),
    focusBorder: BorderSide(color: _lilac, width: 2),
    cardRadius: BorderRadius.all(Radius.circular(8)),
    chipRadius: BorderRadius.all(Radius.circular(999)),
    chipBackground: Color(0x1F8C52FF),
    focusGlow: [BoxShadow(color: Color(0x66A99BFF), blurRadius: 12)],
  ),
  // Ordenador y tele: barra lateral clásica y filas en carrusel. Móvil: barra
  // abajo, filas clásicas y ficha moderna.
  layout: {
    'global': {
      'navbarPosition': 'left',
      'sidebarStyle': 'classic',
      'homeRowsStyle': 'carousel',
      'mediaBarMode': 'moonfin',
    },
    'mobile': {
      'navbarPosition': 'bottom',
      'bottomNavbarStyle': 'strip',
      'homeRowsStyle': 'v1',
      'detailScreenStyle': 'modern',
    },
  },
);
