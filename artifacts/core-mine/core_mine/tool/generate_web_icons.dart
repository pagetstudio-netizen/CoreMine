import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  final sourceFile = File('assets/images/app_launcher_icon.png');
  if (!sourceFile.existsSync()) {
    throw StateError('Missing source icon: ${sourceFile.path}');
  }

  final source = img.decodeImage(sourceFile.readAsBytesSync());
  if (source == null) {
    throw FormatException('Unable to decode ${sourceFile.path}');
  }

  for (final size in [192, 512]) {
    final icon = _makeSquareIcon(source, size);
    File('web/icons/Icon-$size.png').writeAsBytesSync(img.encodePng(icon));
  }

  final favicon = _makeSquareIcon(source, 512);
  File('web/favicon.png').writeAsBytesSync(img.encodePng(favicon));
  File('web/icons/app_launcher_icon.png')
      .writeAsBytesSync(img.encodePng(favicon));
}

img.Image _makeSquareIcon(img.Image source, int size) {
  final canvas = img.Image(width: size, height: size, numChannels: 4);
  img.fill(canvas, color: img.ColorRgba8(11, 13, 18, 255));

  final logo = img.copyResize(
    source,
    width: (size * 0.78).round(),
    interpolation: img.Interpolation.average,
  );
  img.compositeImage(
    canvas,
    logo,
    dstX: (size - logo.width) ~/ 2,
    dstY: (size - logo.height) ~/ 2,
  );
  return canvas;
}
