import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

Uri? _cachedArtworkUri;

/// Materializes the bundled droplet artwork (`assets/images/viorik_logo.png`) once
/// into the app temp directory so both Android Media3 notifications and iOS Control
/// Center / Lockscreen artwork (`MediaItem.artUri`) render the droplet logo cleanly.
Future<Uri?> resolveDefaultNotificationArtworkUri() async {
  if (_cachedArtworkUri != null) return _cachedArtworkUri;
  if (kIsWeb) return null;

  try {
    final target = File('${Directory.systemTemp.path}/viorik_media_artwork.png');
    if (!await target.exists() || await target.length() == 0) {
      final bytes = await rootBundle.load('assets/images/viorik_logo.png');
      await target.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
    }
    _cachedArtworkUri = Uri.file(target.path);
    return _cachedArtworkUri;
  } catch (_) {
    return null;
  }
}
