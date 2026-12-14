import 'dart:io' show Platform;

/// Version du système, ex. « Version 18.2 (Build 22C152) » → « 18.2 » sur iOS.
///
/// Sur Android, `Platform.operatingSystemVersion` renvoie la version du noyau
/// Linux, pas celle d'Android : plutôt que d'envoyer une valeur trompeuse, on
/// n'envoie rien. La valeur n'est qu'informative côté serveur (elle ne sert pas
/// au ciblage). Pour la transmettre quand même, passez-la à `AppPub.configure`
/// via `osVersion:` (par exemple depuis `device_info_plus`).
String? osVersion() {
  try {
    if (Platform.isAndroid) return null;
    final match = RegExp(r'\d+(\.\d+)+').firstMatch(Platform.operatingSystemVersion);
    return match?.group(0);
  } catch (_) {
    return null;
  }
}
