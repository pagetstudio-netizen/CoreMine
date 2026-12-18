import 'package:flutter/material.dart' as material;

/// Fallback implementation for non-web builds.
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

  @override
  material.Widget build(material.BuildContext context) =>
      material.Image.network(
        source,
        width: width,
        height: height,
        fit: fit,
      );
}
