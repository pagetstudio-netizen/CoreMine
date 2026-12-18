import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart' as material;

/// Displays an image in the browser without letting its DOM element intercept
/// pointer events intended for Flutter controls rendered above or below it.
class PointerTransparentHtmlImage extends material.StatelessWidget {
  const PointerTransparentHtmlImage({
    required this.source,
    this.width,
    this.height,
    this.fit,
    super.key,
  });

  final String source;
  final double? width;
  final double? height;
  final material.BoxFit? fit;

  static final Map<String, String> _registeredViews = {};
  static int _nextViewId = 0;

  String _viewType() {
    final key = '$source|${fit?.name ?? 'contain'}';
    return _registeredViews.putIfAbsent(key, () {
      final viewType = 'core-mine-image-${_nextViewId++}';
      ui_web.platformViewRegistry.registerViewFactory(viewType, (viewId) {
        final image = html.ImageElement()
          ..src = source
          ..draggable = false;
        image.style
          ..display = 'block'
          ..width = '100%'
          ..height = '100%'
          ..objectFit = _objectFit
          ..pointerEvents = 'none'
          ..userSelect = 'none';
        return image;
      });
      return viewType;
    });
  }

  String get _objectFit => switch (fit) {
        material.BoxFit.fill => 'fill',
        material.BoxFit.cover => 'cover',
        material.BoxFit.contain ||
        material.BoxFit.fitWidth ||
        material.BoxFit.fitHeight ||
        material.BoxFit.scaleDown ||
        material.BoxFit.none ||
        null =>
          'contain',
      };

  @override
  material.Widget build(material.BuildContext context) => material.SizedBox(
        width: width,
        height: height,
        child: material.HtmlElementView(viewType: _viewType()),
      );
}
