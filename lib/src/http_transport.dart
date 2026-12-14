import 'package:http/http.dart' as http;

import 'client.dart';

/// Transport par défaut, fondé sur le paquet `http` : fonctionne sur iOS,
/// Android, le web et le desktop.
class HttpTransport implements AppPubTransport {
  HttpTransport([http.Client? client]) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<TransportResponse> post(
    Uri url, {
    required Map<String, String> headers,
    required String body,
    required Duration timeout,
  }) async {
    // .timeout() lève une TimeoutException, que ParseClient marque comme
    // « à réessayer ».
    final res = await _client.post(url, headers: headers, body: body).timeout(timeout);
    return TransportResponse(res.statusCode, res.body);
  }
}
