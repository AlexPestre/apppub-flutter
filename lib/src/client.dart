import 'dart:async';
import 'dart:convert';

/// Erreur renvoyée par le SDK.
///
/// [retriable] vaut `true` pour les pannes réseau, les timeouts, les erreurs
/// 5xx et 429 : l'événement mérite d'être rejoué. Les autres erreurs (jeton
/// expiré, application suspendue, paramètre invalide) sont définitives.
class AppPubException implements Exception {
  const AppPubException(this.message, {this.code, this.retriable = false});

  final String message;
  final int? code;
  final bool retriable;

  @override
  String toString() => 'AppPubException($message${code != null ? ', code $code' : ''})';
}

/// Réponse HTTP brute, telle que rendue par un [AppPubTransport].
class TransportResponse {
  const TransportResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

/// Transport HTTP du SDK.
///
/// Le cœur ne dépend d'aucune bibliothèque HTTP : c'est ce qui le rend
/// testable sans réseau. L'implémentation par défaut, `HttpTransport`, utilise
/// le paquet `http`. Doit lever une [TimeoutException] en cas de dépassement
/// du délai, et n'importe quelle autre exception en cas de panne réseau.
abstract class AppPubTransport {
  Future<TransportResponse> post(
    Uri url, {
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  });
}

/// Client REST des Cloud Functions AppPub.
class ParseClient {
  ParseClient({
    required String appId,
    required String restApiKey,
    required AppPubTransport transport,
    String serverUrl = 'https://api.apppub.fr',
    Duration timeout = const Duration(seconds: 5),
    void Function(String message)? log,
  })  : _appId = appId,
        _restApiKey = restApiKey,
        _transport = transport,
        _timeout = timeout,
        _log = log,
        _baseUrl = serverUrl.endsWith('/') ? serverUrl.substring(0, serverUrl.length - 1) : serverUrl {
    if (appId.isEmpty) throw ArgumentError('AppPub: appId requis');
    if (restApiKey.isEmpty) throw ArgumentError('AppPub: restApiKey requis');
  }

  final String _appId;
  final String _restApiKey;
  final String _baseUrl;
  final Duration _timeout;
  final AppPubTransport _transport;
  final void Function(String message)? _log;

  /// Appelle une Cloud Function et renvoie le contenu de `result`.
  Future<Object?> call(String fn, Map<String, Object?> params) async {
    final url = Uri.parse('$_baseUrl/functions/${Uri.encodeComponent(fn)}');
    _log?.call('→ $fn ${jsonEncode(params)}');

    TransportResponse res;
    try {
      res = await _transport.post(
        url,
        headers: {
          'X-Parse-Application-Id': _appId,
          'X-Parse-REST-API-Key': _restApiKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(params),
        timeout: _timeout,
      );
    } on TimeoutException {
      // Réseau et timeout : ça vaut la peine de réessayer.
      throw AppPubException('Timeout sur $fn', retriable: true);
    } catch (_) {
      throw AppPubException('Réseau indisponible sur $fn', retriable: true);
    }

    Map<String, Object?>? payload;
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) payload = decoded.cast<String, Object?>();
    } catch (_) {
      payload = null;
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final error = payload?['error'];
      final code = payload?['code'];
      throw AppPubException(
        error is String ? error : 'Erreur HTTP ${res.statusCode} sur $fn',
        code: code is num ? code.toInt() : res.statusCode,
        // 5xx et 429 valent un nouvel essai ; les 4xx sont des erreurs d'appel.
        retriable: res.statusCode >= 500 || res.statusCode == 429,
      );
    }

    _log?.call('← $fn ${res.body}');
    return payload?['result'];
  }
}
