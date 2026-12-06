import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Marks a request as coming from the Gallery app, so the server reports the Gallery version instead of the
/// upstream base version it shows stock Immich apps (server/src/gallery/utils/client-version.ts).
const kGalleryAppHeader = 'x-gallery-app';

Future<Map<String, String>> galleryAppHeaders() async {
  // The server recognizes the fork by the presence of a non-empty header, even
  // in a background engine where native package metadata can be unavailable.
  const unavailable = {kGalleryAppHeader: 'unknown'};
  try {
    final version = (await PackageInfo.fromPlatform()).version;
    return version.isEmpty ? unavailable : {kGalleryAppHeader: version};
  } on MissingPluginException {
    return unavailable;
  } on PlatformException {
    return unavailable;
  }
}
