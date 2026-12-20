// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

void downloadAssetImageImpl(String assetPath, String fileName) {
  final normalized = assetPath.replaceFirst(RegExp(r'^/+'), '');
  final url = Uri.base.resolve('/assets/$normalized').toString();
  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', fileName)
    ..style.display = 'none';
  html.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
}
