/// SDK AppPub pour Flutter.
///
/// ```dart
/// await AppPub.configure(const AppPubConfig(
///   sdkKey: 'ap_…',
///   appId: 'rE7LNg…',
///   restApiKey: '…',
/// ));
///
/// // dans l'interface
/// const AdBanner(placement: 'home_bottom')
/// ```
library;

import 'src/client.dart';
import 'src/core.dart';
import 'src/http_transport.dart';
import 'src/platform_info.dart';
import 'src/prefs_storage.dart';
import 'src/types.dart';

export 'src/ad_banner.dart' show AdBanner, AdBannerCallback;
export 'src/client.dart' show AppPubException, AppPubTransport, TransportResponse;
export 'src/core.dart' show AppPubCore, sdkVersion;
export 'src/http_transport.dart' show HttpTransport;
export 'src/prefs_storage.dart' show SharedPreferencesStorage;
export 'src/storage.dart' show MemoryStorage;
export 'src/types.dart';

/// Point d'entrée du SDK. Une seule instance par application.
abstract final class AppPub {
  /// Instance bas niveau, pour un rendu personnalisé ou les tests.
  static AppPubCore get instance => sharedAppPubCore;

  /// Initialise le SDK. À appeler une fois, au démarrage de l'application,
  /// avant d'afficher une bannière.
  ///
  /// ```dart
  /// WidgetsFlutterBinding.ensureInitialized();
  /// await AppPub.configure(AppPubConfig(
  ///   sdkKey: 'ap_…',
  ///   appId: 'rE7LNg…',
  ///   restApiKey: '…',
  ///   appVersion: '2.1.0',
  ///   country: 'FR',
  ///   language: 'fr-FR',
  ///   externalUserId: user?.id,
  /// ));
  /// ```
  ///
  /// [storage] remplace `shared_preferences`, [transport] remplace le paquet
  /// `http`, [osVersion] force la version du système (utile sur Android, où
  /// elle n'est pas détectée).
  static Future<void> configure(
    AppPubConfig config, {
    StorageAdapter? storage,
    AppPubTransport? transport,
    String? osVersion,
  }) {
    return sharedAppPubCore.configure(
      config,
      storage: storage ?? SharedPreferencesStorage(),
      transport: transport ?? HttpTransport(),
      platform: detectPlatform(),
      osVersion: osVersion ?? detectOsVersion(),
    );
  }

  /// Déclare le code de parrainage de l'utilisateur courant.
  ///
  /// Appelable à tout moment. L'application hôte reste seule responsable de son
  /// obtention — via ReferralKit, son propre backend, ou un lien d'installation.
  static Future<void> setReferral(String? code, {String? programKey}) =>
      sharedAppPubCore.setReferral(code, programKey: programKey);

  /// Efface le code de parrainage, typiquement à la déconnexion.
  static Future<void> clearReferral() => sharedAppPubCore.clearReferral();

  /// Code de parrainage actuellement transmis.
  static String? get referralCode => sharedAppPubCore.referralCode;

  /// Met à jour l'identifiant utilisateur sans reconfigurer le SDK.
  static void setExternalUserId(String? externalUserId) => sharedAppPubCore.setExternalUserId(externalUserId);

  /// Demande une bannière, pour un rendu personnalisé (sinon, utiliser [AdBanner]).
  static Future<BannerResponse> fetchBanner({required String placement, String? format}) =>
      sharedAppPubCore.fetchBanner(placement: placement, format: format);

  /// Confirme l'affichage d'une bannière, quand elle est réellement visible.
  static Future<void> trackImpression(String token) => sharedAppPubCore.trackImpression(token);

  /// Enregistre un clic, après avoir ouvert le lien.
  static Future<void> trackClick(String token) => sharedAppPubCore.trackClick(token);

  /// Envoie tout de suite les impressions en attente de confirmation.
  /// `AdBanner` l'appelle déjà au passage en arrière-plan.
  static Future<void> flushImpressions() => sharedAppPubCore.flushImpressions();
}
