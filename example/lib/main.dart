import 'package:apppub/apppub.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Clé SDK : apppub.fr → Mes apps → votre application. Ce n'est pas un secret.
  await AppPub.start('ap_REMPLACER', appVersion: '1.0.0', debug: true);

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
