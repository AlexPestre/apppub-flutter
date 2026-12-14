import 'package:apppub/apppub.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Valeurs de l'espace AppPub (https://apppub.fr) → Mes apps → Intégration.
  // Aucune n'est un secret : elles sont conçues pour vivre dans un binaire mobile.
  await AppPub.configure(const AppPubConfig(
    sdkKey: 'ap_REMPLACER',
    appId: 'REMPLACER_APP_ID',
    restApiKey: 'REMPLACER_REST_KEY',
    appVersion: '1.0.0',
    country: 'FR',
    language: 'fr-FR',
    debug: true,
  ));

  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AppPub',
      home: Scaffold(
        appBar: AppBar(title: const Text('Exemple AppPub')),
        body: const Center(child: Text('Contenu de votre application')),
        bottomNavigationBar: SafeArea(
          child: Center(
            heightFactor: 1,
            child: AdBanner(
              placement: 'home_bottom',
              onLoad: (banner) => debugPrint('Bannière ${banner.campaignId} affichée'),
              onNoFill: (reason) => debugPrint('Aucune bannière ($reason)'),
            ),
          ),
        ),
      ),
    );
  }
}
