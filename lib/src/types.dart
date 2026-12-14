/// Types publics du SDK AppPub.
library;

/// Plateforme de l'appareil, telle que transmise au serveur.
enum AppPubPlatform {
  ios('ios'),
  android('android'),
  web('web'),
  other('other');

  const AppPubPlatform(this.wire);

  /// Valeur envoyée au serveur.
  final String wire;
}

/// Configuration du SDK, passée une fois à [AppPub.configure].
class AppPubConfig {
  const AppPubConfig({
    required this.sdkKey,
    this.appId = defaultAppId,
    this.restApiKey = defaultRestApiKey,
    this.serverUrl = defaultServerUrl,
    this.externalUserId,
    this.referralCode,
    this.programKey,
    this.appVersion,
    this.country,
    this.language,
    this.batchImpressions = true,
    this.impressionFlushDelay = const Duration(seconds: 90),
    this.timeout = const Duration(seconds: 5),
    this.debug = false,
  });

  /// Le relais AppPub. Jamais Back4App en dur : le jour où le backend change
  /// d'hébergeur, seule la destination du relais change.
  static const String defaultServerUrl = 'https://api.apppub.fr';

  /// App ID de la régie AppPub. Public, commun à toutes les applications.
  static const String defaultAppId = 'rE7LNgVNZvT3LBrAbRNjRbTTVEFbxy65ErlvS8Qw';

  /// Clé REST publique de la régie AppPub, commune à toutes les applications.
  /// Ce n'est pas un secret : elle est faite pour vivre dans un binaire.
  static const String defaultRestApiKey = 'q66FVNcYHdHiW6o2eJ8aQgOPkg09WI1NdzGMEXAy';

  /// Clé publique de l'application éditeur, créée dans l'espace AppPub.
  final String sdkKey;

  /// App ID de la régie. Par défaut [defaultAppId] : inutile de le fournir.
  final String appId;

  /// Clé REST de la régie. Par défaut [defaultRestApiKey] : inutile de la fournir.
  final String restApiKey;

  /// Adresse du serveur. Par défaut le relais `https://api.apppub.fr`.
  final String serverUrl;

  /// Identifiant utilisateur côté app hôte. Doit correspondre au referrerId ReferralKit.
  final String? externalUserId;

  /// Code de parrainage connu au démarrage. Modifiable ensuite via `setReferral`.
  final String? referralCode;

  /// Étiquette de reporting, rapproche AppPub et ReferralKit.
  final String? programKey;

  /// Version de l'application hôte, ex. "2.1.0". Sert au ciblage par version.
  final String? appVersion;

  /// Code pays ISO à deux lettres, ex. "FR". Sert au ciblage géographique.
  final String? country;

  /// Langue, ex. "fr-FR".
  final String? language;

  /// Regroupe la confirmation d'affichage avec la demande de bannière suivante :
  /// une requête serveur par bannière au lieu de deux. Défaut : true.
  final bool batchImpressions;

  /// Délai maximal avant d'envoyer seules les confirmations en attente, quand
  /// aucune nouvelle bannière n'est demandée entre-temps. Défaut : 90 s.
  final Duration impressionFlushDelay;

  /// Timeout des appels réseau. Défaut : 5 s.
  final Duration timeout;

  /// Active les logs de diagnostic (via `debugPrint` côté Flutter).
  final bool debug;
}

/// Image d'une bannière.
class BannerAsset {
  const BannerAsset({this.url, this.width, this.height});

  factory BannerAsset.fromJson(Object? raw) {
    if (raw is! Map) return const BannerAsset();
    return BannerAsset(
      url: _string(raw['url']),
      width: _int(raw['width']),
      height: _int(raw['height']),
    );
  }

  final String? url;
  final int? width;
  final int? height;
}

/// Réponse de `getBanner` : [BannerFill] quand une campagne est disponible,
/// [BannerNoFill] sinon.
sealed class BannerResponse {
  const BannerResponse();

  /// Décode le champ `result` renvoyé par la Cloud Function `getBanner`.
  factory BannerResponse.fromJson(Object? raw) {
    if (raw is Map && raw['fill'] == true && raw['token'] is String && raw['clickUrl'] is String) {
      return BannerFill.fromJson(raw);
    }
    return BannerNoFill(reason: raw is Map ? _string(raw['reason']) : null);
  }

  bool get isFill => this is BannerFill;
}

/// Une bannière à afficher.
class BannerFill extends BannerResponse {
  const BannerFill({
    required this.token,
    required this.campaignId,
    required this.creativeId,
    required this.placementId,
    required this.format,
    required this.image,
    required this.clickUrl,
    this.width,
    this.height,
    this.altText,
    this.headline,
    this.body,
    this.ctaLabel,
    this.referralApplied = false,
    this.referralSource = 'none',
    this.refreshSeconds = 60,
    this.servedAt,
  });

  factory BannerFill.fromJson(Map<dynamic, dynamic> raw) {
    return BannerFill(
      token: raw['token'] as String,
      campaignId: _string(raw['campaignId']) ?? '',
      creativeId: _string(raw['creativeId']) ?? '',
      placementId: _string(raw['placementId']) ?? '',
      format: _string(raw['format']) ?? '',
      image: BannerAsset.fromJson(raw['image']),
      width: _int(raw['width']),
      height: _int(raw['height']),
      altText: _string(raw['altText']),
      headline: _string(raw['headline']),
      body: _string(raw['body']),
      ctaLabel: _string(raw['ctaLabel']),
      clickUrl: raw['clickUrl'] as String,
      referralApplied: raw['referralApplied'] == true,
      referralSource: _string(raw['referralSource']) ?? 'none',
      refreshSeconds: _int(raw['refreshSeconds']) ?? 60,
      servedAt: _string(raw['servedAt']),
    );
  }

  /// Jeton signé, à renvoyer pour confirmer l'affichage et le clic.
  final String token;
  final String campaignId;
  final String creativeId;
  final String placementId;
  final String format;
  final BannerAsset image;

  /// Taille d'affichage en points logiques (ex. 320 × 50).
  final int? width;
  final int? height;

  final String? altText;
  final String? headline;
  final String? body;
  final String? ctaLabel;

  /// Lien de destination, déjà calculé par le serveur, code de parrainage inclus.
  final String clickUrl;
  final bool referralApplied;
  final String referralSource;

  /// Délai conseillé avant de demander la bannière suivante.
  final int refreshSeconds;
  final String? servedAt;
}

/// Rien à afficher (aucune campagne, plafond atteint, app suspendue…).
class BannerNoFill extends BannerResponse {
  const BannerNoFill({this.reason});

  final String? reason;
}

/// Stockage persistant du SDK. Le cœur ne connaît que cette interface.
abstract class StorageAdapter {
  Future<String?> getItem(String key);
  Future<void> setItem(String key, String value);
  Future<void> removeItem(String key);
}

/// Informations sur l'appareil, telles que vues par le SDK.
class DeviceInfo {
  const DeviceInfo({
    required this.deviceId,
    required this.platform,
    required this.sdkVersion,
    this.osVersion,
  });

  final String deviceId;
  final AppPubPlatform platform;
  final String? osVersion;
  final String sdkVersion;
}

String? _string(Object? v) => v is String ? v : null;

int? _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v);
  return null;
}
