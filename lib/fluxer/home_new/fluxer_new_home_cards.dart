// FluxerPlayer: las tarjetas apaisadas del inicio nuevo: lo que se está viendo
// (con lo que queda) y lo recomendado, con el logotipo sobre la imagen.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show ImageApi;

import '../../data/models/aggregated_item.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/home/home_row_card_image.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../fluxer_strings.dart';
import '../motion/fluxer_card_flight.dart';
import '../motion/fluxer_focus_glide.dart';
import '../motion/fluxer_motion.dart';
import '../motion/fluxer_progress.dart';
import '../posters/fluxer_poster_info.dart';
import 'fluxer_home_preview.dart';
import 'fluxer_new_home_hero.dart';

class FluxerWideCard extends StatefulWidget {
  const FluxerWideCard({
    super.key,
    required this.item,
    required this.images,
    required this.width,
    required this.height,
    required this.watching,
    required this.focused,
    required this.focusColor,
    required this.onTap,
    required this.onLongPress,
    required this.prefs,
    this.row = '',
    this.showRating = true,
    this.preview,
    this.onHover,
  });

  final AggregatedItem item;
  final ImageApi images;
  final double width;
  final double height;

  /// A medias o el siguiente capítulo: con lo que queda.
  final bool watching;
  final bool focused;
  final Color focusColor;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final UserPreferences prefs;

  /// Su fila, para no confundirla con la misma en otra.
  final String row;
  final bool showRating;
  final FluxerHomePreview? preview;
  final VoidCallback? onHover;

  @override
  State<FluxerWideCard> createState() => _FluxerWideCardState();
}

class _FluxerWideCardState extends State<FluxerWideCard> {
  bool _hovered = false;

  AggregatedItem get _item => widget.item;

  String? get _image {
    final backdrop = carouselBackdropUrl(_item, widget.images);
    if (backdrop != null) return backdrop;
    if (_item.thumbImageTag case final tag?) return widget.images.getThumbImageUrl(_item.id, maxWidth: 960, tag: tag);
    return resolvePrimaryImageUrl(_item, widget.images, maxWidth: 960);
  }

  String? get _logo {
    if (_item.logoImageTag case final tag?) return widget.images.getLogoImageUrl(_item.id, maxWidth: 480, tag: tag);
    if ((_item.parentLogoItemId, _item.seriesLogoImageTag) case (final id?, final tag?)) {
      return widget.images.getLogoImageUrl(id, maxWidth: 480, tag: tag);
    }
    return null;
  }

  /// La nota, si en Ajustes no se ha quitado la de TMDb o la comunidad.
  String? get _rating {
    final rating = _item.communityRating;
    if (rating == null || rating <= 0 || !_showsRating) return null;
    final text = rating.toStringAsFixed(1);
    return Localizations.localeOf(context).languageCode == 'es' ? text.replaceFirst('.', ',') : text;
  }

  bool get _showsRating => widget.prefs.get(UserPreferences.homeRowsEnabledRatings).split(',').any((source) => source.trim() == 'stars');

  /// Como la banda de las carátulas: ni las sagas ni lo que aún no está.
  bool get _showsQuality =>
      widget.watching ||
      (_item.rawData['FluxerSaga'] != true && FluxerPosterInfo.showsFor(id: _item.id, serverId: _item.serverId, type: _item.type));

  bool get _progress => !widget.prefs.get(UserPreferences.hideHomeWatchProgress);

  /// [part]: lo visto, mientras la barra crece hasta donde se ha dejado.
  String _line(BuildContext context, [double? part]) {
    final s = FluxerStrings.of(context);
    if (!widget.watching) {
      return [
        if (_item.type == 'Movie') s.newHomeMovie,
        if (_item.type == 'Series') s.newHomeShow,
        if (_item.productionYear != null) '${_item.productionYear}',
      ].join(' · ');
    }
    final total = _item.runtime;
    final seen = _item.playbackPosition;
    var left = _progress && total != null && seen != null && seen > Duration.zero && total > seen ? total - seen : null;
    if (left != null && part != null) left = total! * (1 - part);
    return [
      ?_item.seasonEpisodeLabel(AppLocalizations.of(context)),
      if (left != null) s.newHomeLeft(fluxerDuration(left)) else if (_item.type == 'Episode') _item.name,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final radius = BorderRadius.circular((h * 0.066).clamp(8, 16));
    final name = _item.seriesName ?? _item.name;
    final label = _line(context);
    final rating = widget.watching || !widget.showRating ? null : _rating;
    final image = _image;
    final picture = image == null
        ? null
        : BoundedNetworkImage(
            imageUrl: image,
            maxWidth: 960,
            fadeInDuration: FluxerMotion.imageFade(context),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
    final logo = _logo;
    final played = _item.playedPercentage ?? 0;
    final title = Text(
      name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: math.max(13, h * 0.115), height: 1.15, fontWeight: FontWeight.w800, color: Colors.white),
    );
    return Semantics(
      button: true,
      label: [name, if (label.isNotEmpty) label, ?rating].join(', '),
      excludeSemantics: true,
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          setState(() => _hovered = true);
          widget.onHover?.call();
        },
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onLongPress,
          child: AnimatedScale(
            scale: !widget.focused && !_hovered ? 1 : FluxerMotion.on(context) ? 1.05 : 1.025,
            duration: Duration(milliseconds: FluxerMotion.on(context) ? 220 : 140),
            curve: Curves.easeOutCubic,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: Stack(children: [FluxerFlightSource(
                image: picture,
                aspect: widget.width / h,
                focused: widget.focused,
                child: Container(
                width: widget.width,
                height: h,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColorScheme.surface,
                  borderRadius: radius,
                  boxShadow: [if (widget.focused) BoxShadow(color: widget.focusColor.withValues(alpha: 0.4), blurRadius: 16, spreadRadius: 2)],
                ),
                child: FluxerPreviewArea(
                  preview: widget.preview,
                  row: widget.row,
                  item: _item,
                  focused: widget.focused,
                  builder: (context, video) => Stack(
                    fit: StackFit.expand,
                    children: [
                      ?picture,
                      ?video,
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00030815), Color(0x99030815), Color(0xF0030815)],
                            stops: [0.25, 0.6, 1],
                          ),
                        ),
                      ),
                      if (_showsQuality)
                        Positioned(
                          left: h * 0.075,
                          top: h * 0.075,
                          child: FluxerQualityText(
                            key: ValueKey(_item.id),
                            itemId: _item.id,
                            itemType: _item.type,
                            builder: Text.new,
                            catalan: h * 0.12,
                            color: (quality, back, ink) => Container(
                              padding: EdgeInsets.symmetric(horizontal: h * 0.05, vertical: h * 0.018),
                              decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(h * 0.028)),
                              child: Text(quality, style: TextStyle(fontSize: h * 0.085, height: 1.2, fontWeight: FontWeight.w900, color: ink)),
                            ),
                          ),
                        ),
                      Positioned(
                        left: h * 0.1,
                        right: h * 0.1,
                        bottom: h * 0.08,
                        child: FluxerProgress(
                          id: widget.watching && _progress ? '${_item.serverId}|${_item.id}' : null,
                          value: (played / 100).clamp(0.0, 1.0),
                          builder: (context, part, moving) {
                            final line = _line(context, moving ? part : null);
                            return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (logo == null)
                              title
                            else
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: h * 0.95, maxHeight: h * 0.31),
                                child: OfflineAwareImage(
                                  imageUrl: logo,
                                  fit: BoxFit.contain,
                                  alignment: Alignment.bottomLeft,
                                  errorWidget: (_, _, _) => title,
                                ),
                              ),
                            if (line.isNotEmpty) ...[
                              SizedBox(height: h * 0.035),
                              Text.rich(
                                TextSpan(
                                  text: line,
                                  children: [
                                    if (rating != null) ...[
                                      const TextSpan(text: ' · '),
                                      WidgetSpan(
                                        alignment: PlaceholderAlignment.middle,
                                        child: Icon(Icons.star_rounded, size: math.max(13, h * 0.1), color: fluxerHomeGold),
                                      ),
                                      TextSpan(text: ' $rating', style: const TextStyle(color: fluxerHomeGold)),
                                    ],
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: math.max(11.5, h * 0.088), height: 1.25, fontWeight: FontWeight.w600, color: Colors.white),
                              ),
                            ],
                            if (widget.watching && played > 0 && _progress)
                              Padding(
                                padding: EdgeInsets.only(top: h * 0.045),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: part,
                                    minHeight: math.max(4, h * 0.028),
                                    color: AppColorScheme.accent,
                                    backgroundColor: Colors.white.withValues(alpha: 0.3),
                                  ),
                                ),
                              ),
                          ],
                        );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              )),
                if (widget.focused)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: FluxerGlideRing(
                        decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: widget.focusColor, width: 3)),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
