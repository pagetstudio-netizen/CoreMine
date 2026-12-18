import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' as material;
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'html_asset_image_element_stub.dart'
    if (dart.library.html) 'html_asset_image_element_web.dart' as web_image;

/// Uses the browser's native image element for web assets, matching the
/// rendering strategy used on the login screen.
class Image extends material.StatelessWidget {
  const Image.asset(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit,
  })  : _isAsset = true,
        webHtmlElementStrategy = material.WebHtmlElementStrategy.prefer;

  const Image.network(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit,
    this.webHtmlElementStrategy = material.WebHtmlElementStrategy.prefer,
  }) : _isAsset = false;

  final String source;
  final bool _isAsset;
  final double? width;
  final double? height;
  final material.BoxFit? fit;
  final material.WebHtmlElementStrategy webHtmlElementStrategy;

  material.ImageProvider<Object> get image {
    if (_isAsset) {
      return material.AssetImage(source);
    }
    return material.NetworkImage(source);
  }

  @override
  material.Widget build(material.BuildContext context) {
    // Small controls use Flutter's image cache and normal gesture hit testing.
    // Keep the HTML rendering fallback for large photos and backgrounds.
    final smallAsset = _isAsset &&
        width != null && height != null &&
        width! <= 96 && height! <= 96;
    if (kIsWeb && !smallAsset) {
      final imageUrl =
          _isAsset ? Uri.base.resolve('/assets/$source').toString() : source;
      return web_image.PointerTransparentHtmlImage(
        source: imageUrl,
        width: width,
        height: height,
        fit: fit,
      );
    }

    if (!_isAsset) {
      return material.Image.network(
        source,
        width: width,
        height: height,
        fit: fit,
        webHtmlElementStrategy: webHtmlElementStrategy,
      );
    }

    return material.Image.asset(
      source,
      width: width,
      height: height,
      fit: fit,
    );
  }
}

/// Places an image behind a child as an HTML element on the web. On other
/// platforms, the surrounding decoration remains responsible for the image.
class HtmlImageBackground extends material.StatelessWidget {
  const HtmlImageBackground.asset({
    required this.source,
    required this.child,
    this.fit = material.BoxFit.cover,
    super.key,
  }) : _isAsset = true;

  const HtmlImageBackground.network({
    required this.source,
    required this.child,
    this.fit = material.BoxFit.cover,
    super.key,
  }) : _isAsset = false;

  final String source;
  final bool _isAsset;
  final material.Widget child;
  final material.BoxFit fit;

  @override
  material.Widget build(material.BuildContext context) {
    if (!kIsWeb) {
      return child;
    }

    return material.Stack(
      fit: material.StackFit.expand,
      children: [
        material.Positioned.fill(
          child: _isAsset
              ? Image.asset(source, fit: fit)
              : Image.network(source, fit: fit),
        ),
        PointerInterceptor(child: child),
      ],
    );
  }
}

/// Mirrors Flutter's Container and adds an HTML image layer for box
/// decorations that include an image on the web.
class Container extends material.StatelessWidget {
  const Container({
    super.key,
    this.alignment,
    this.padding,
    this.color,
    this.decoration,
    this.foregroundDecoration,
    this.width,
    this.height,
    this.constraints,
    this.margin,
    this.transform,
    this.transformAlignment,
    this.child,
    this.clipBehavior = material.Clip.none,
  }) : assert(color == null || decoration == null);

  final material.AlignmentGeometry? alignment;
  final material.EdgeInsetsGeometry? padding;
  final material.Color? color;
  final material.Decoration? decoration;
  final material.Decoration? foregroundDecoration;
  final double? width;
  final double? height;
  final material.BoxConstraints? constraints;
  final material.EdgeInsetsGeometry? margin;
  final dynamic transform;
  final material.AlignmentGeometry? transformAlignment;
  final material.Widget? child;
  final material.Clip clipBehavior;

  @override
  material.Widget build(material.BuildContext context) {
    var renderedChild = child;
    final currentDecoration = decoration;
    final boxImage = currentDecoration is material.BoxDecoration
        ? currentDecoration.image
        : null;

    final smallIcon = width != null && height != null &&
        width! <= 96 && height! <= 96;
    if (kIsWeb && boxImage != null && !smallIcon) {
      final provider = boxImage.image;
      final backgroundChild = renderedChild ?? const material.SizedBox.expand();
      if (provider is material.AssetImage) {
        renderedChild = HtmlImageBackground.asset(
          source: provider.assetName,
          fit: boxImage.fit ?? material.BoxFit.cover,
          child: backgroundChild,
        );
      } else if (provider is material.NetworkImage) {
        renderedChild = HtmlImageBackground.network(
          source: provider.url,
          fit: boxImage.fit ?? material.BoxFit.cover,
          child: backgroundChild,
        );
      }
    }

    return material.Container(
      alignment: alignment,
      padding: padding,
      color: color,
      decoration: decoration,
      foregroundDecoration: foregroundDecoration,
      width: width,
      height: height,
      constraints: constraints,
      margin: margin,
      transform: transform,
      transformAlignment: transformAlignment,
      clipBehavior: clipBehavior,
      child: renderedChild,
    );
  }
}
