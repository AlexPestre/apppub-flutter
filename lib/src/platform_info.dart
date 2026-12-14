import 'package:flutter/foundation.dart';

import 'os_version_stub.dart' if (dart.library.io) 'os_version_io.dart' as os;
import 'types.dart';

/// Plateforme courante, au sens d'AppPub.
AppPubPlatform detectPlatform() {
  if (kIsWeb) return AppPubPlatform.web;
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      return AppPubPlatform.ios;
    case TargetPlatform.android:
      return AppPubPlatform.android;
    default:
      return AppPubPlatform.other;
  }
}

/// Version du système, ex. "18.2" sur iOS. `null` sur le web.
String? detectOsVersion() => os.osVersion();
