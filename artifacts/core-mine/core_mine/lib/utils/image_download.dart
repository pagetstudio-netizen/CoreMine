import 'image_download_stub.dart'
    if (dart.library.html) 'image_download_web.dart' as impl;

void downloadAssetImage(String assetPath, String fileName) {
  impl.downloadAssetImageImpl(assetPath, fileName);
}
