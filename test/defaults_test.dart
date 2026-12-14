import 'package:apppub/apppub.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seule la clé SDK est obligatoire', () {
    const config = AppPubConfig(sdkKey: 'ap_test');
    expect(config.appId, AppPubConfig.defaultAppId);
    expect(config.restApiKey, AppPubConfig.defaultRestApiKey);
    expect(config.serverUrl, 'https://api.apppub.fr');
    expect(AppPubConfig.defaultAppId, isNotEmpty);
    expect(AppPubConfig.defaultRestApiKey, isNotEmpty);
  });

  test('les valeurs explicites restent prioritaires', () {
    const config = AppPubConfig(sdkKey: 'ap_test', appId: 'AUTRE', restApiKey: 'CLE');
    expect(config.appId, 'AUTRE');
    expect(config.restApiKey, 'CLE');
  });
}
