import 'package:shared_preferences/shared_preferences.dart';

import 'types.dart';

/// Stockage persistant par défaut, fondé sur `shared_preferences`
/// (NSUserDefaults sur iOS, SharedPreferences sur Android, localStorage sur le web).
///
/// Sans persistance, l'identifiant de terminal changerait à chaque lancement :
/// le plafonnement de fréquence et le comptage d'utilisateurs uniques
/// deviendraient faux.
class SharedPreferencesStorage implements StorageAdapter {
  SharedPreferencesStorage([SharedPreferences? prefs]) : _prefs = prefs;

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _instance async => _prefs ??= await SharedPreferences.getInstance();

  @override
  Future<String?> getItem(String key) async => (await _instance).getString(key);

  @override
  Future<void> setItem(String key, String value) async {
    await (await _instance).setString(key, value);
  }

  @override
  Future<void> removeItem(String key) async {
    await (await _instance).remove(key);
  }
}
