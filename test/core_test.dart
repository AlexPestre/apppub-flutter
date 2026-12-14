// Tests du cœur du SDK AppPub, avec un transport simulé.
//
//   flutter test
//
// Portage des 26 tests du SDK React Native (sdk/react-native/tests/run.ts) :
// paramètres envoyés, no-fill, déduplication, file d'attente hors ligne et
// confirmation groupée des impressions.

import 'dart:async';
import 'dart:convert';

import 'package:apppub/apppub.dart';
import 'package:flutter_test/flutter_test.dart';

class Call {
  Call(this.fn, this.params);

  final String fn;
  final Map<String, Object?> params;
}

/// Transport simulé : réponses par fonction, codes HTTP, pannes réseau.
class FakeTransport implements AppPubTransport {
  FakeTransport({this.responses = const {}, this.status = const {}, this.networkError = const {}});

  /// Réponse par fonction : une valeur, ou une fonction du numéro d'appel.
  final Map<String, Object?> responses;
  final Map<String, int> status;
  final Set<String> networkError;

  final List<Call> calls = [];
  final Map<String, int> _counters = {};

  List<Call> callsTo(String fn) => calls.where((c) => c.fn == fn).toList();

  @override
  Future<TransportResponse> post(
    Uri url, {
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  }) async {
    final fn = Uri.decodeComponent(url.path.split('/functions/').last);
    final params = (jsonDecode(body) as Map).cast<String, Object?>();
    calls.add(Call(fn, params));
    final n = _counters[fn] = (_counters[fn] ?? 0) + 1;

    if (networkError.contains(fn)) throw Exception('network down');

    final code = status[fn] ?? 200;
    if (code < 200 || code >= 300) {
      return TransportResponse(code, jsonEncode({'error': 'boom', 'code': 141}));
    }
    final raw = responses[fn];
    final result = raw is Object? Function(int) ? raw(n) : raw;
    return TransportResponse(200, jsonEncode({'result': result ?? {'fill': false}}));
  }
}

const fill = {
  'fill': true,
  'token': 'tok_1',
  'campaignId': 'c1',
  'creativeId': 'cr1',
  'placementId': 'p1',
  'format': 'banner_320x50',
  'image': {'url': 'https://cdn/x.png', 'width': 320, 'height': 50},
  'width': 320,
  'height': 50,
  'altText': null,
  'headline': null,
  'body': null,
  'ctaLabel': null,
  'clickUrl': 'https://boutique.fr/promo?ref=A3F9C2&ap_c=c1',
  'referralApplied': true,
  'referralSource': 'sdk',
  'refreshSeconds': 60,
  'servedAt': '2026-07-25T12:00:00.000Z',
};

AppPubConfig config({
  String? referralCode,
  String? appVersion,
  String? country,
  String? language,
  bool batchImpressions = true,
  Duration impressionFlushDelay = const Duration(seconds: 90),
}) =>
    AppPubConfig(
      sdkKey: 'ap_test',
      appId: 'APPID',
      restApiKey: 'RESTKEY',
      referralCode: referralCode,
      appVersion: appVersion,
      country: country,
      language: language,
      batchImpressions: batchImpressions,
      impressionFlushDelay: impressionFlushDelay,
    );

Future<AppPubCore> makeSdk(
  FakeTransport transport, {
  AppPubConfig? cfg,
  StorageAdapter? storage,
}) async {
  final sdk = AppPubCore();
  await sdk.configure(
    cfg ?? config(),
    transport: transport,
    storage: storage ?? MemoryStorage(),
    platform: AppPubPlatform.ios,
    osVersion: '18.2',
  );
  return sdk;
}

/// Laisse s'exécuter les tâches lancées sans attente (flushPending, etc.).
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  group('Utilitaires', () {
    test('le deviceId est un UUID v4 persistant', () async {
      final storage = MemoryStorage();
      final sdk = await makeSdk(FakeTransport(), storage: storage);
      final first = sdk.deviceInfo?.deviceId;
      expect(first, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));

      final sdk2 = await makeSdk(FakeTransport(), storage: storage);
      expect(sdk2.deviceInfo?.deviceId, first);
    });

    test('la réponse du serveur est décodée en BannerFill', () {
      final res = BannerResponse.fromJson(fill);
      expect(res, isA<BannerFill>());
      final banner = res as BannerFill;
      expect(banner.clickUrl, fill['clickUrl']);
      expect(banner.image.width, 320);
      expect(banner.refreshSeconds, 60);
      expect(banner.referralApplied, isTrue);
    });

    test('une réponse incomplète est un no-fill, pas une erreur', () {
      expect(BannerResponse.fromJson({'fill': true}), isA<BannerNoFill>());
      expect(BannerResponse.fromJson(null), isA<BannerNoFill>());
    });
  });

  group('Parrainage', () {
    test('le code passé à configure est retenu', () async {
      final sdk = await makeSdk(FakeTransport(), cfg: config(referralCode: 'A3F9C2'));
      expect(sdk.referralCode, 'A3F9C2');
    });

    test('setReferral met à jour le code à chaud', () async {
      final sdk = await makeSdk(FakeTransport());
      expect(sdk.referralCode, isNull);
      await sdk.setReferral('ZZZ999');
      expect(sdk.referralCode, 'ZZZ999');
    });

    test('le code survit à un redémarrage du SDK', () async {
      final storage = MemoryStorage();
      final sdk = await makeSdk(FakeTransport(), storage: storage);
      await sdk.setReferral('PERSIST1');

      final sdk2 = await makeSdk(FakeTransport(), storage: storage);
      expect(sdk2.referralCode, 'PERSIST1');
    });

    test('clearReferral efface le code, y compris du stockage', () async {
      final storage = MemoryStorage();
      final sdk = await makeSdk(FakeTransport(), cfg: config(referralCode: 'A3F9C2'), storage: storage);
      await sdk.clearReferral();
      expect(sdk.referralCode, isNull);

      final sdk2 = await makeSdk(FakeTransport(), storage: storage);
      expect(sdk2.referralCode, isNull);
    });

    test('une chaîne vide équivaut à pas de code', () async {
      final sdk = await makeSdk(FakeTransport());
      await sdk.setReferral('');
      expect(sdk.referralCode, isNull);
    });

    test('le code est transmis à getBanner', () async {
      final t = FakeTransport(responses: {'getBanner': fill});
      final sdk = await makeSdk(t, cfg: config(referralCode: 'A3F9C2'));
      await sdk.fetchBanner(placement: 'home_bottom');
      expect(t.callsTo('getBanner').first.params['referralCode'], 'A3F9C2');
    });

    test("un code déclaré après configure part dans l'appel suivant", () async {
      final t = FakeTransport(responses: {'getBanner': fill});
      final sdk = await makeSdk(t);

      await sdk.fetchBanner(placement: 'home_bottom');
      expect(t.calls[0].params.containsKey('referralCode'), isTrue);
      expect(t.calls[0].params['referralCode'], isNull);

      await sdk.setReferral('LATE42');
      await sdk.fetchBanner(placement: 'home_bottom');
      expect(t.calls[1].params['referralCode'], 'LATE42');
    });
  });

  group('Serving', () {
    test('getBanner envoie le contexte complet', () async {
      final t = FakeTransport(responses: {'getBanner': fill});
      final sdk = await makeSdk(t, cfg: config(appVersion: '2.1.0', country: 'FR', language: 'fr-FR'));
      await sdk.fetchBanner(placement: 'home_bottom', format: 'banner_320x50');

      final p = t.calls[0].params;
      expect(p['sdkKey'], 'ap_test');
      expect(p['placement'], 'home_bottom');
      expect(p['format'], 'banner_320x50');
      expect(p['platform'], 'ios');
      expect(p['osVersion'], '18.2');
      expect(p['appVersion'], '2.1.0');
      expect(p['country'], 'FR');
      expect(p['language'], 'fr-FR');
      expect(p['sdkVersion'], sdkVersion);
      expect(p['deviceId'], isNotNull);
    });

    test("l'appel part vers le relais avec les en-têtes Parse", () async {
      final t = _HeaderSpy();
      final sdk = AppPubCore();
      await sdk.configure(config(), transport: t, storage: MemoryStorage(), platform: AppPubPlatform.ios);
      await sdk.fetchBanner(placement: 'x');
      expect(t.url.toString(), 'https://api.apppub.fr/functions/getBanner');
      expect(t.headers['X-Parse-Application-Id'], 'APPID');
      expect(t.headers['X-Parse-REST-API-Key'], 'RESTKEY');
    });

    test("un no-fill est renvoyé sans lever d'erreur", () async {
      final t = FakeTransport(responses: {
        'getBanner': {'fill': false, 'reason': 'no_creative'},
      });
      final sdk = await makeSdk(t);
      final res = await sdk.fetchBanner(placement: 'home_bottom');
      expect(res, isA<BannerNoFill>());
      expect((res as BannerNoFill).reason, 'no_creative');
    });

    test("une erreur serveur remonte à l'appelant", () async {
      final sdk = await makeSdk(FakeTransport(status: {'getBanner': 400}));
      await expectLater(
        sdk.fetchBanner(placement: 'home_bottom'),
        throwsA(isA<AppPubException>().having((e) => e.message, 'message', 'boom').having((e) => e.retriable, 'retriable', isFalse)),
      );
    });

    test('un timeout est une erreur à réessayer', () async {
      final sdk = AppPubCore();
      await sdk.configure(config(), transport: _TimeoutTransport(), storage: MemoryStorage());
      await expectLater(
        sdk.fetchBanner(placement: 'x'),
        throwsA(isA<AppPubException>().having((e) => e.retriable, 'retriable', isTrue)),
      );
    });

    test('appeler une méthode sans configure lève une erreur explicite', () async {
      final sdk = AppPubCore();
      await expectLater(
        sdk.fetchBanner(placement: 'x'),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('configure()'))),
      );
    });
  });

  group('Télémétrie', () {
    test("trackImpression n'envoie qu'une fois par jeton", () async {
      final t = FakeTransport(responses: {
        'trackImpression': {'ok': true},
      });
      final sdk = await makeSdk(t, cfg: config(batchImpressions: false));

      await sdk.trackImpression('tok_1');
      await sdk.trackImpression('tok_1');
      await sdk.trackImpression('tok_2');

      expect(t.callsTo('trackImpression').length, 2);
    });

    test("trackClick n'envoie qu'une fois par jeton", () async {
      final t = FakeTransport(responses: {
        'trackClick': {'ok': true},
      });
      final sdk = await makeSdk(t, cfg: config(referralCode: 'A3F9C2'));

      await sdk.trackClick('tok_1');
      await sdk.trackClick('tok_1');

      final calls = t.callsTo('trackClick');
      expect(calls.length, 1);
      expect(calls.first.params['referralCode'], 'A3F9C2');
    });

    test('une panne réseau ne fait jamais échouer trackImpression', () async {
      final sdk = await makeSdk(FakeTransport(networkError: {'trackImpression'}), cfg: config(batchImpressions: false));
      await sdk.trackImpression('tok_1'); // ne doit pas lever
      expect(sdk.pendingCount, 1);
    });

    test('les événements en attente sont rejoués au retour du réseau', () async {
      final down = FakeTransport(networkError: {'trackImpression'});
      final storage = MemoryStorage();
      final sdk = await makeSdk(down, cfg: config(batchImpressions: false), storage: storage);
      await sdk.trackImpression('tok_1');
      expect(sdk.pendingCount, 1);

      // Réseau rétabli : on reconfigure avec un transport qui répond, en
      // gardant l'état de la file (même instance).
      final up = FakeTransport(responses: {'getBanner': fill});
      final pending = sdk.pendingCount;
      await sdk.configure(config(batchImpressions: false), transport: up, storage: storage, platform: AppPubPlatform.ios);
      expect(sdk.pendingCount, pending);

      await sdk.fetchBanner(placement: 'home_bottom');
      await settle();

      expect(sdk.pendingCount, 0);
      expect(up.callsTo('trackImpression'), isNotEmpty);
    });

    test("une erreur définitive n'est pas mise en file d'attente", () async {
      final sdk = await makeSdk(FakeTransport(status: {'trackImpression': 400}), cfg: config(batchImpressions: false));
      await sdk.trackImpression('tok_1');
      expect(sdk.pendingCount, 0);
    });

    test("la file d'attente est plafonnée", () async {
      final sdk = await makeSdk(FakeTransport(networkError: {'trackImpression'}), cfg: config(batchImpressions: false));
      for (var i = 0; i < 60; i++) {
        await sdk.trackImpression('tok_$i');
      }
      expect(sdk.pendingCount, lessThanOrEqualTo(50));
    });
  });

  group('Confirmation groupée (une requête par bannière)', () {
    test("par défaut, l'impression attend la demande suivante", () async {
      final t = FakeTransport(responses: {'getBanner': fill});
      final sdk = await makeSdk(t);
      await sdk.trackImpression('tok_1');
      expect(t.callsTo('trackImpression'), isEmpty);
      expect(sdk.deferredCount, 1);

      await sdk.fetchBanner(placement: 'home_bottom');
      expect(t.callsTo('getBanner').first.params['impressions'], ['tok_1']);
      expect(sdk.deferredCount, 0);
    });

    test('sans impression en attente, aucun champ impressions', () async {
      final t = FakeTransport(responses: {'getBanner': fill});
      final sdk = await makeSdk(t);
      await sdk.fetchBanner(placement: 'home_bottom');
      expect(t.calls[0].params.containsKey('impressions'), isFalse);
    });

    test('si la demande échoue, les impressions restent en attente', () async {
      final storage = MemoryStorage();
      final sdk = await makeSdk(FakeTransport(networkError: {'getBanner'}), storage: storage);
      await sdk.trackImpression('tok_1');
      await expectLater(sdk.fetchBanner(placement: 'home_bottom'), throwsA(isA<AppPubException>()));
      expect(sdk.deferredCount, 1);

      final up = FakeTransport(responses: {'getBanner': fill});
      await sdk.configure(config(), transport: up, storage: storage, platform: AppPubPlatform.ios);
      await sdk.fetchBanner(placement: 'home_bottom');
      expect(up.callsTo('getBanner').first.params['impressions'], ['tok_1']);
    });

    test('flushImpressions envoie tout de suite (passage en arrière-plan)', () async {
      final t = FakeTransport(responses: {
        'trackImpression': {'ok': true},
      });
      final sdk = await makeSdk(t);
      await sdk.trackImpression('tok_1');
      await sdk.trackImpression('tok_2');
      await sdk.flushImpressions();
      expect(t.callsTo('trackImpression').length, 2);
      expect(sdk.deferredCount, 0);
    });

    test('sans nouvelle bannière, envoi seul après le délai', () async {
      final t = FakeTransport(responses: {
        'trackImpression': {'ok': true},
      });
      final sdk = await makeSdk(t, cfg: config(impressionFlushDelay: const Duration(milliseconds: 20)));
      await sdk.trackImpression('tok_1');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(t.callsTo('trackImpression').length, 1);
    });

    test("une impression déjà confirmée n'est jamais remise en attente", () async {
      final t = FakeTransport(responses: {'getBanner': fill});
      final sdk = await makeSdk(t);
      await sdk.trackImpression('tok_1');
      await sdk.fetchBanner(placement: 'home_bottom');
      await sdk.trackImpression('tok_1');
      expect(sdk.deferredCount, 0);
    });

    test('au-delà de 10 impressions en attente, envoi immédiat', () async {
      final t = FakeTransport(responses: {
        'trackImpression': {'ok': true},
      });
      final sdk = await makeSdk(t);
      for (var i = 0; i < 10; i++) {
        await sdk.trackImpression('tok_$i');
      }
      expect(t.callsTo('trackImpression').length, 10);
      expect(sdk.deferredCount, 0);
    });
  });
}

class _HeaderSpy implements AppPubTransport {
  Uri url = Uri();
  Map<String, String> headers = {};

  @override
  Future<TransportResponse> post(Uri url, {required Map<String, String> headers, required String body, required Duration timeout}) async {
    this.url = url;
    this.headers = headers;
    return TransportResponse(200, jsonEncode({'result': {'fill': false}}));
  }
}

class _TimeoutTransport implements AppPubTransport {
  @override
  Future<TransportResponse> post(Uri url, {required Map<String, String> headers, required String body, required Duration timeout}) {
    return Future<TransportResponse>.error(TimeoutException('trop long'));
  }
}
