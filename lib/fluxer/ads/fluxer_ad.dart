// FluxerPlayer: Publicidad del inicio. Es una fila del Hub (kind «ad») con el
// alto y el ancho de una fila normal: HTML, imagen o vídeo (sin sonido, en
// bucle). En la tele, si el Hub da una imagen para la tele, sale esa en vez
// del HTML o de la general; con imagen, también puede haber una propia para
// el ordenador y otra para el móvil. Al pulsarla puede abrir una web (no en
// la tele). El alto elegido (una fila, el detalle de una fila o las dos
// cosas) es el máximo. Imagen, vídeo o HTML salen enteros y centrados: si no
// caben, se encogen sin recortarse ni estirarse.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:moonfin_native_video/moonfin_native_video.dart' show UnscaledPlatformView;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../data/models/home_row.dart';
import '../../ui/widgets/carousel_panel.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../util/platform_detection.dart';

class FluxerAd {
  const FluxerAd({
    required this.type,
    this.html,
    this.url,
    this.tvImage,
    this.desktopImage,
    this.mobileImage,
    this.actionUrl,
    this.height = 'row',
    this.aspect,
    this.tvAspect,
    this.desktopAspect,
    this.mobileAspect,
  });

  /// html, image o video.
  final String type;
  final String? html;
  final String? url;
  final String? tvImage;

  /// Con imagen: la propia del ordenador y la del móvil (si no, la general).
  final String? desktopImage;
  final String? mobileImage;
  final String? actionUrl;

  /// row, detail o row_detail.
  final String height;

  /// Ancho entre alto de la imagen (y de la de la tele), si el Hub lo sabe.
  final double? aspect;
  final double? tvAspect;
  final double? desktopAspect;
  final double? mobileAspect;

  /// La clave con la que va en el elemento de la fila.
  static const rawKey = 'FluxerAd';

  static FluxerAd? fromRaw(Object? raw) {
    if (raw is! Map) return null;
    String? text(String key) {
      final value = raw[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    final type = text('type');
    if (type == null) return null;
    return FluxerAd(
      type: type,
      html: text('html'),
      url: text('url'),
      tvImage: text('tv_image'),
      desktopImage: text('desktop_image'),
      mobileImage: text('mobile_image'),
      actionUrl: raw['action'] == 'url' ? text('action_url') : null,
      height: text('height') ?? 'row',
      aspect: _positive(raw['aspect']),
      tvAspect: _positive(raw['tv_aspect']),
      desktopAspect: _positive(raw['desktop_aspect']),
      mobileAspect: _positive(raw['mobile_aspect']),
    );
  }

  static double? _positive(Object? value) {
    final number = value is num ? value.toDouble() : double.tryParse('$value');
    return number != null && number > 0 ? number : null;
  }

  /// La publicidad de una fila del inicio, o null si no lo es.
  static FluxerAd? ofRow(HomeRow row) =>
      row.items.length == 1 ? fromRaw(row.items.first.rawData[rawKey]) : null;

  /// La imagen que toca en este aparato, con su forma si se sabe; null si
  /// no hay imagen (HTML o vídeo).
  (String, double?)? get shownImage {
    if (PlatformDetection.isTV && tvImage != null) return (tvImage!, tvAspect);
    if (type != 'image' || url == null) return null;
    if (PlatformDetection.useMobileUi && mobileImage != null) return (mobileImage!, mobileAspect);
    if (PlatformDetection.useDesktopUi && desktopImage != null) return (desktopImage!, desktopAspect);
    return (url!, aspect);
  }

  double? get _shownAspect => shownImage?.$2;

  /// El alto de la fila del anuncio, partiendo de [row], lo que miden los
  /// pósteres de una fila normal (con el margen del anuncio). Lo
  /// elegido en el Hub es el máximo: si la imagen ocupa todo el [width] con
  /// menos alto, la fila se queda en ese alto (más [padding]).
  double rowHeight(double row, double desktopScale, {double? width, double padding = 16}) {
    final max = switch (height) {
      'detail' => carouselPanelHeight(desktopScale) + 16,
      'row_detail' => row + carouselPanelGap(desktopScale) + carouselPanelHeight(desktopScale),
      _ => row,
    };
    final shape = _shownAspect;
    if (shape == null || width == null || width <= 0) return max;
    final fitted = width / shape + padding;
    return fitted < max ? fitted : max;
  }

  /// En la tele no hay navegador: no se abre nada.
  bool get hasAction => actionUrl != null && !PlatformDetection.isTV;

  Future<void> open() async {
    final target = actionUrl;
    if (!hasAction || target == null) return;
    final uri = Uri.tryParse(target);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}

/// El anuncio, ocupando el sitio que le dan.
class FluxerAdView extends StatelessWidget {
  const FluxerAdView({super.key, required this.ad, required this.focused, required this.focusColor});

  final FluxerAd ad;
  final bool focused;
  final Color focusColor;

  @override
  Widget build(BuildContext context) {
    final Widget content;
    final image = ad.shownImage;
    if (image != null) {
      content = _AdImage(url: image.$1);
    } else {
      content = switch (ad.type) {
        'html' when ad.html != null => _AdHtml(html: ad.html!),
        'video' when ad.url != null => _AdVideo(url: ad.url!),
        _ => const SizedBox.shrink(),
      };
    }
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: focused ? Border.all(color: focusColor, width: 3) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: MouseRegion(
          cursor: ad.hasAction ? SystemMouseCursors.click : MouseCursor.defer,
          child: content,
        ),
      ),
    );
  }
}

class _AdImage extends StatelessWidget {
  const _AdImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => OfflineAwareImage(
        imageUrl: url,
        fit: BoxFit.contain,
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      );
}

/// El HTML del Hub en un recuadro web, sin barras ni navegación: los enlaces
/// no se abren (pulsar hace lo que diga el Hub).
class _AdHtml extends StatefulWidget {
  const _AdHtml({required this.html});

  final String html;

  @override
  State<_AdHtml> createState() => _AdHtmlState();
}

class _AdHtmlState extends State<_AdHtml> {
  WebViewController? _controller;

  // Si el contenido no cabe, se encoge entero (sin cortarse) y siempre va
  // centrado.
  static String _page(String html) => '<!DOCTYPE html><html><head>'
      '<meta name="viewport" content="width=device-width, initial-scale=1">'
      '<style>html,body{margin:0;padding:0;width:100%;height:100%;overflow:hidden;background:transparent}'
      '#fx{position:absolute;left:0;top:0;width:100%;transform-origin:0 0}</style>'
      '</head><body><div id="fx">$html</div><script>'
      '(function(){var e=document.getElementById("fx");'
      'function fit(){e.style.transform="none";e.style.width="100%";'
      'var W=innerWidth,H=innerHeight,w=Math.max(e.scrollWidth,W),h=e.scrollHeight;'
      'e.style.width=w+"px";var s=Math.min(1,W/w,H/h);'
      'e.style.transform="translate("+(W-w*s)/2+"px,"+Math.max(0,(H-h*s)/2)+"px) scale("+s+")";}'
      'addEventListener("resize",fit);addEventListener("load",fit);fit();'
      'new MutationObserver(fit).observe(e,{subtree:true,childList:true});})();'
      '</script></body></html>';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _AdHtml oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) unawaited(_controller?.loadHtmlString(_page(widget.html)));
  }

  Future<void> _load() async {
    if (WebViewPlatform.instance == null) return;
    try {
      var first = true;
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (request) {
            // Solo la propia página; nada de salir a otra web.
            if (first) {
              first = false;
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ));
      try {
        await controller.setBackgroundColor(const Color(0x00000000));
      } on UnimplementedError {
        // Sin fondo transparente: se queda el de la página.
      }
      await controller.loadHtmlString(_page(widget.html));
      if (mounted) setState(() => _controller = controller);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    // Los toques y el ratón van a la fila, no a la página.
    return IgnorePointer(child: UnscaledPlatformView(child: WebViewWidget(controller: controller)));
  }
}

/// Un vídeo sin sonido, en bucle.
class _AdVideo extends StatefulWidget {
  const _AdVideo({required this.url});

  final String url;

  @override
  State<_AdVideo> createState() => _AdVideoState();
}

class _AdVideoState extends State<_AdVideo> {
  late final Player _player = Player();
  late final VideoController _video = VideoController(_player);

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _player.setVolume(0);
      await _player.setPlaylistMode(PlaylistMode.single);
      await _player.open(Media(widget.url));
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant _AdVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) unawaited(_player.open(Media(widget.url)));
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Video(controller: _video, controls: NoVideoControls, fit: BoxFit.contain, fill: Colors.transparent);
}
