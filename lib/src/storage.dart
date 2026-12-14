import 'dart:math';

import 'types.dart';

/// Clés de persistance, identiques à celles du SDK React Native.
abstract final class StorageKeys {
  static const String deviceId = '@apppub/deviceId';
  static const String referralCode = '@apppub/referralCode';
  static const String programKey = '@apppub/programKey';
}

/// Stockage en mémoire : tests, et repli si aucun stockage persistant n'est fourni.
class MemoryStorage implements StorageAdapter {
  final Map<String, String> _map = {};

  @override
  Future<String?> getItem(String key) async => _map[key];

  @override
  Future<void> setItem(String key, String value) async {
    _map[key] = value;
  }

  @override
  Future<void> removeItem(String key) async {
    _map.remove(key);
  }
}

/// Identifiant de terminal, généré une fois puis persisté.
///
/// Volontairement anonyme : ni IDFA, ni Advertising ID, ni empreinte matérielle.
/// Un simple UUID v4 local, effacé avec les données de l'application. Cela évite
/// les déclarations App Tracking Transparency et le consentement publicitaire,
/// au prix d'un comptage d'utilisateurs uniques approximatif après réinstallation.
Future<String> getOrCreateDeviceId(StorageAdapter storage) async {
  final existing = await storage.getItem(StorageKeys.deviceId);
  if (existing != null && existing.isNotEmpty) return existing;
  final generated = uuidV4();
  await storage.setItem(StorageKeys.deviceId, generated);
  return generated;
}

/// UUID v4 sans dépendance externe.
String uuidV4([Random? random]) {
  final rnd = random ?? _secureOrDefault();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variante RFC 4122
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20, 32)}';
}

Random _secureOrDefault() {
  try {
    return Random.secure();
  } catch (_) {
    // Plateforme sans source sécurisée : suffisant ici, l'identifiant n'a
    // aucune valeur de sécurité.
    return Random();
  }
}
