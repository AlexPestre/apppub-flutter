import 'dart:async';

import 'client.dart';
import 'storage.dart';
import 'types.dart';

/// Version du SDK, envoyée au serveur avec chaque demande de bannière.
const String sdkVersion = '0.3.0';

/// Instance partagée, utilisée par la façade `AppPub` et par défaut par `AdBanner`.
final AppPubCore sharedAppPubCore = AppPubCore();

const int _maxPending = 50;
const int _maxAttempts = 3;

/// Le serveur traite au plus 10 confirmations par demande de bannière.
const int _maxDeferred = 10;

class _PendingEvent {
  const _PendingEvent(this.fn, this.params, this.attempts);

  final String fn;
  final Map<String, Object?> params;
  final int attempts;
}

/// Cœur du SDK, sans aucune dépendance Flutter.
///
/// Portage fidèle de `sdk/react-native/src/core.ts`, la spécification de
/// référence : mêmes paramètres envoyés, même gestion du no-fill, même
/// déduplication, même file d'attente hors ligne, même regroupement des
/// confirmations d'affichage.
///
/// Tout ce qui dépend de la plateforme — stockage, transport HTTP, détection
/// d'OS — est injecté dans [configure]. La classe `AppPub` s'en charge pour
/// une application Flutter.
class AppPubCore {
  ParseClient? _client;
  AppPubConfig? _config;
  StorageAdapter _storage = MemoryStorage();
  AppPubPlatform _platform = AppPubPlatform.other;
  String? _osVersion;

  String? _deviceId;
  String? _referralCode;
  String? _programKey;
  String? _externalUserId;

  /// Jetons déjà confirmés, pour ne pas envoyer deux fois la même impression.
  final Set<String> _seenImpressions = {};
  final Set<String> _seenClicks = {};

  /// Événements de télémétrie non transmis, rejoués au prochain appel réussi.
  List<_PendingEvent> _pending = [];

  /// Impressions vues, à confirmer avec la prochaine demande de bannière.
  List<String> _deferred = [];
  Timer? _deferredTimer;

  Future<void>? _ready;

  /// Destination des logs de diagnostic (`AppPubConfig.debug`).
  void Function(String message) logger = _defaultLogger;

  // ---------------------------------------------------------------- cycle de vie

  /// Initialise le SDK. À appeler une fois, au démarrage de l'application.
  Future<void> configure(
    AppPubConfig config, {
    required AppPubTransport transport,
    StorageAdapter? storage,
    AppPubPlatform? platform,
    String? osVersion,
  }) {
    if (config.sdkKey.isEmpty) throw ArgumentError('AppPub: sdkKey requis');

    _config = config;
    _externalUserId = config.externalUserId;
    _client = ParseClient(
      appId: config.appId,
      restApiKey: config.restApiKey,
      serverUrl: config.serverUrl,
      timeout: config.timeout,
      transport: transport,
      log: config.debug ? (m) => logger('[AppPub] $m') : null,
    );

    if (storage != null) _storage = storage;
    if (platform != null) _platform = platform;
    _osVersion = osVersion;

    final ready = _bootstrap(config);
    _ready = ready;
    return ready;
  }

  Future<void> _bootstrap(AppPubConfig config) async {
    _deviceId = await getOrCreateDeviceId(_storage);

    // Le code passé à configure() gagne sur celui persisté : l'app hôte fait foi.
    if (config.referralCode != null) {
      await setReferral(config.referralCode, programKey: config.programKey);
    } else {
      _referralCode = await _storage.getItem(StorageKeys.referralCode);
      _programKey = config.programKey ?? await _storage.getItem(StorageKeys.programKey);
    }
  }

  Future<void> _ensureReady() async {
    final ready = _ready;
    if (ready == null) {
      throw StateError('AppPub: appelez configure() avant toute autre méthode');
    }
    await ready;
  }

  bool get isConfigured => _client != null;

  // ---------------------------------------------------------------- parrainage

  /// Déclare le code de parrainage de l'utilisateur courant.
  ///
  /// Appelable à tout moment — au démarrage, après la connexion, après un
  /// changement de compte. Les bannières déjà affichées gardent leur URL ; les
  /// suivantes intègrent le nouveau code. Une chaîne vide équivaut à `null`.
  Future<void> setReferral(String? code, {String? programKey}) async {
    _referralCode = (code != null && code.isNotEmpty) ? code : null;
    if (programKey != null) _programKey = programKey;

    final referral = _referralCode;
    if (referral != null) {
      await _storage.setItem(StorageKeys.referralCode, referral);
    } else {
      await _storage.removeItem(StorageKeys.referralCode);
    }

    final program = _programKey;
    if (program != null) await _storage.setItem(StorageKeys.programKey, program);
  }

  /// Efface le code, typiquement à la déconnexion.
  Future<void> clearReferral() async {
    _referralCode = null;
    await _storage.removeItem(StorageKeys.referralCode);
  }

  String? get referralCode => _referralCode;

  String? get programKey => _programKey;

  /// Met à jour l'identifiant utilisateur sans reconfigurer le SDK.
  void setExternalUserId(String? externalUserId) {
    _externalUserId = externalUserId;
  }

  DeviceInfo? get deviceInfo {
    final id = _deviceId;
    if (id == null) return null;
    return DeviceInfo(deviceId: id, platform: _platform, osVersion: _osVersion, sdkVersion: sdkVersion);
  }

  // ---------------------------------------------------------------- serving

  /// Demande une bannière pour un emplacement.
  ///
  /// Renvoie [BannerNoFill] quand rien n'est à afficher ; lève une
  /// [AppPubException] en cas d'erreur réseau ou serveur.
  Future<BannerResponse> fetchBanner({required String placement, String? format}) async {
    await _ensureReady();
    final config = _config!;
    final client = _client!;

    // Les impressions en attente partent avec cette demande (une requête au
    // lieu de deux). En cas d'échec, elles sont remises en attente.
    final confirmations = _takeDeferred();

    Object? raw;
    try {
      raw = await client.call('getBanner', {
        'sdkKey': config.sdkKey,
        'placement': placement,
        if (format != null) 'format': format,
        'deviceId': _deviceId,
        'platform': _platform.wire,
        if (_osVersion != null) 'osVersion': _osVersion,
        if (config.appVersion != null) 'appVersion': config.appVersion,
        'sdkVersion': sdkVersion,
        if (config.country != null) 'country': config.country,
        if (config.language != null) 'language': config.language,
        if (_externalUserId != null) 'externalUserId': _externalUserId,
        'referralCode': _referralCode,
        if (confirmations.isNotEmpty) 'impressions': confirmations,
      });
    } catch (_) {
      _restoreDeferred(confirmations);
      rethrow;
    }

    // Un appel réussi prouve que le réseau est revenu : on vide la file.
    unawaited(flushPending());

    return BannerResponse.fromJson(raw);
  }

  // ---------------------------------------------------------------- télémétrie

  /// Confirme l'affichage d'une bannière. À appeler quand elle est réellement
  /// visible, pas à la construction du widget.
  ///
  /// Idempotent par jeton, ne lève jamais d'erreur réseau.
  Future<void> trackImpression(String token) async {
    await _ensureReady();
    if (!_seenImpressions.add(token)) return;

    if (_config!.batchImpressions) {
      _deferred.add(token);
      if (_deferred.length >= _maxDeferred) {
        await flushImpressions();
      } else {
        _armDeferredTimer();
      }
      return;
    }

    await _sendImpression(token);
  }

  Future<void> _sendImpression(String token) {
    final config = _config!;
    return _send('trackImpression', {
      'sdkKey': config.sdkKey,
      'token': token,
      'platform': _platform.wire,
      if (config.country != null) 'country': config.country,
    });
  }

  /// Enregistre un clic. Purement informatif : l'URL à ouvrir est déjà connue
  /// du widget, donc cet appel ne doit jamais retarder l'ouverture du lien.
  ///
  /// Idempotent par jeton, ne lève jamais d'erreur réseau.
  Future<void> trackClick(String token) async {
    await _ensureReady();
    if (!_seenClicks.add(token)) return;

    final config = _config!;
    await _send('trackClick', {
      'sdkKey': config.sdkKey,
      'token': token,
      if (_externalUserId != null) 'externalUserId': _externalUserId,
      'referralCode': _referralCode,
      'platform': _platform.wire,
      if (config.country != null) 'country': config.country,
    });
  }

  /// Envoie un événement, ou le met en file d'attente si le réseau est coupé.
  Future<void> _send(String fn, Map<String, Object?> params) async {
    final client = _client;
    if (client == null) return;
    try {
      await client.call(fn, params);
      unawaited(flushPending());
    } on AppPubException catch (err) {
      if (err.retriable) _enqueue(_PendingEvent(fn, params, 1));
      // Une erreur non retriable (jeton expiré, app désactivée) est définitive :
      // inutile de la rejouer, et hors de question de faire échouer l'appelant.
      if (_config?.debug == true) logger('[AppPub] $fn échoué : ${err.message}');
    } catch (err) {
      if (_config?.debug == true) logger('[AppPub] $fn échoué : $err');
    }
  }

  void _enqueue(_PendingEvent event) {
    if (_pending.length >= _maxPending) _pending.removeAt(0);
    _pending.add(event);
  }

  /// Rejoue les événements en attente. Silencieux par construction.
  Future<void> flushPending() async {
    final client = _client;
    if (_pending.isEmpty || client == null) return;

    final queue = _pending;
    _pending = [];

    for (final event in queue) {
      try {
        await client.call(event.fn, event.params);
      } on AppPubException catch (err) {
        if (err.retriable && event.attempts < _maxAttempts) {
          _enqueue(_PendingEvent(event.fn, event.params, event.attempts + 1));
        }
      } catch (_) {
        // Erreur inattendue : abandon de l'événement.
      }
    }
  }

  /// Événements de télémétrie en attente de réseau.
  int get pendingCount => _pending.length;

  /// Impressions vues mais pas encore transmises.
  int get deferredCount => _deferred.length;

  /// Envoie tout de suite les impressions en attente, une par une. À appeler
  /// quand l'app passe en arrière-plan (le widget `AdBanner` le fait).
  Future<void> flushImpressions() async {
    if (_client == null) return;
    final tokens = _takeDeferred();
    for (final token in tokens) {
      await _sendImpression(token);
    }
  }

  List<String> _takeDeferred() {
    _deferredTimer?.cancel();
    _deferredTimer = null;
    final n = _deferred.length < _maxDeferred ? _deferred.length : _maxDeferred;
    final taken = _deferred.sublist(0, n);
    _deferred = _deferred.sublist(n);
    return taken;
  }

  void _restoreDeferred(List<String> tokens) {
    if (tokens.isEmpty) return;
    _deferred = [...tokens, ..._deferred];
    _armDeferredTimer();
  }

  void _armDeferredTimer() {
    if (_deferredTimer != null || _deferred.isEmpty) return;
    final delay = _config?.impressionFlushDelay ?? const Duration(seconds: 90);
    _deferredTimer = Timer(delay, () {
      _deferredTimer = null;
      unawaited(flushImpressions());
    });
  }

  /// Annule les minuteries et réinitialise l'état — tests, ou changement de compte.
  void reset() {
    _deferredTimer?.cancel();
    _deferredTimer = null;
    _client = null;
    _config = null;
    _storage = MemoryStorage();
    _platform = AppPubPlatform.other;
    _osVersion = null;
    _deviceId = null;
    _referralCode = null;
    _programKey = null;
    _externalUserId = null;
    _seenImpressions.clear();
    _seenClicks.clear();
    _pending = [];
    _deferred = [];
    _ready = null;
  }
}

void _defaultLogger(String message) {
  // ignore: avoid_print
  print(message);
}
