# apppub (Flutter)

SDK AppPub pour Flutter : affiche une bannière publicitaire et injecte le code
de parrainage dans le lien de destination.

Même comportement et même protocole que les SDK React Native et Swift 0.2.0 :
une application peut passer de l'un à l'autre sans changement côté AppPub.

Fonctionne sur iOS, Android et le web.

---

## Installation

Le paquet n'est pas publié sur pub.dev. On l'ajoute depuis le dossier du projet AppPub :

```yaml
# pubspec.yaml de votre application
dependencies:
  apppub:
    path: ../AppPub/sdk/flutter/apppub   # à adapter
```

Ou depuis un dépôt Git privé :

```yaml
dependencies:
  apppub:
    git:
      url: git@github.com:votre-compte/apppub.git
      path: sdk/flutter/apppub
```

Puis `flutter pub get`.

Dépendances tirées automatiquement : `http`, `shared_preferences` (persistance
de l'identifiant de terminal et du code de parrainage) et `url_launcher`
(ouverture du lien au clic).

### Ouverture des liens (url_launcher)

- **iOS** : rien à faire pour les liens `https`.
- **Android 11 et plus** : déclarer la consultation des navigateurs dans
  `android/app/src/main/AndroidManifest.xml`, au même niveau que `<application>` :

```xml
<queries>
  <intent>
    <action android:name="android.intent.action.VIEW" />
    <data android:scheme="https" />
  </intent>
</queries>
```

---

## Configuration

Une fois, au démarrage de l'application.

```dart
import 'package:apppub/apppub.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppPub.configure(const AppPubConfig(
    sdkKey: 'ap_…',          // espace AppPub → Mes apps → Intégration
    appId: 'rE7LNg…',        // App ID Back4App de l'application AppPub
    restApiKey: '…',         // REST API key Back4App
    appVersion: '2.1.0',     // ciblage par version
    country: 'FR',
    language: 'fr-FR',
  ));

  runApp(const MonApp());
}
```

Aucune de ces valeurs n'est un secret : le `sdkKey` et la REST API key sont
conçus pour vivre dans un binaire mobile. Toute la logique sensible — sélection
de campagne, budget, facturation — reste côté serveur.

**Serveur : le relais `https://api.apppub.fr`, utilisé par défaut.** Ne mettez
jamais l'adresse de Back4App en dur : le jour où le backend change d'hébergeur,
seule la destination du relais change, et les versions déjà publiées de
l'application continuent de fonctionner. `serverUrl` ne sert qu'aux tests.

| Option | Défaut | Rôle |
|---|---|---|
| `externalUserId` | — | identifiant utilisateur, doit correspondre au referrerId ReferralKit |
| `referralCode` | — | code de parrainage connu au démarrage |
| `programKey` | — | étiquette de reporting partagée avec ReferralKit |
| `batchImpressions` | `true` | confirmation d'affichage groupée avec la bannière suivante |
| `impressionFlushDelay` | 90 s | envoi des confirmations en attente sans nouvelle bannière |
| `timeout` | 5 s | délai des appels réseau |
| `debug` | `false` | journal des appels dans la console |

### Une requête par bannière

La confirmation d'affichage accompagne la demande de bannière suivante au lieu
de partir seule : une requête serveur par bannière au lieu de deux. Les
confirmations en attente partent seules quand l'app passe en arrière-plan (le
widget `AdBanner` s'en charge), au bout de 90 secondes, ou dès que 10 sont en
attente. `AppPub.flushImpressions()` force l'envoi.

---

## Affichage d'une bannière

```dart
const AdBanner(placement: 'home_bottom')
```

C'est tout. Le widget gère le chargement, l'impression, le clic et le
rafraîchissement automatique. Quand aucune campagne n'est disponible, il ne
réserve aucun espace (ou affiche `fallback`).

```dart
AdBanner(
  placement: 'home_bottom',
  format: 'banner_320x50',                  // sinon celui de l'emplacement
  impressionDelay: const Duration(seconds: 1),
  autoRefresh: true,
  fallback: const MonContenuDeSecours(),
  onLoad: (banner) {},
  onNoFill: (reason) {},
  onClick: (banner) {},
  onError: (error) {},
)
```

Une impression n'est comptée que si la bannière est affichée depuis
`impressionDelay`, que l'application est au premier plan et que l'écran qui la
contient est celui du dessus.

Pour réserver la place d'une bannière 320 × 50 en bas d'écran :

```dart
Scaffold(
  body: …,
  bottomNavigationBar: const SafeArea(
    child: Center(heightFactor: 1, child: AdBanner(placement: 'home_bottom')),
  ),
)
```

---

## Parrainage

Le SDK n'appelle **jamais** ReferralKit. C'est votre application qui obtient le
code, comme elle veut, et le lui transmet.

```dart
// après connexion, quand le code est connu
await AppPub.setReferral(code);

// à la déconnexion
await AppPub.clearReferral();
```

`setReferral` est appelable à tout moment. Les bannières déjà affichées gardent
leur URL ; les suivantes intègrent le nouveau code. Le SDK persiste la dernière
valeur connue et la réutilise au lancement suivant.

**Sans code, tout fonctionne quand même** : la bannière s'affiche et le clic part
sans paramètre `ref`. Le mode d'injection (`?ref=CODE` ou code dans le chemin) se
règle campagne par campagne dans la régie AppPub, pas ici.

---

## Ce qui se passe au clic

L'URL de destination est calculée **par le serveur au moment de l'affichage**,
code de parrainage inclus. Au clic, le SDK ouvre l'URL immédiatement (navigateur
externe ou App Store), puis envoie la télémétrie en tâche de fond.

Si la télémétrie échoue (réseau coupé), elle est mise en file d'attente et
rejouée au prochain appel réussi. La file est plafonnée à 50 événements et chaque
événement est retenté 3 fois au maximum.

---

## Vie privée

L'identifiant de terminal est un UUID aléatoire généré localement — ni IDFA, ni
Advertising ID, ni empreinte matérielle. Il disparaît avec les données de
l'application. Pas de déclaration App Tracking Transparency à faire pour ce SDK.

La version d'Android n'est pas détectée (Dart n'expose que celle du noyau) ; pour
la transmettre, passez-la à `AppPub.configure(…, osVersion: '14')`, par exemple
depuis `device_info_plus`. Elle n'est qu'informative.

---

## API

| Membre | Rôle |
|---|---|
| `AppPub.configure(config)` | Initialise le SDK. À appeler une fois. |
| `AppPub.setReferral(code)` | Déclare le code de parrainage. |
| `AppPub.clearReferral()` | Efface le code. |
| `AppPub.setExternalUserId(id)` | Met à jour l'identifiant utilisateur. |
| `AppPub.flushImpressions()` | Envoie les confirmations en attente. |
| `AdBanner(placement: …)` | Widget d'affichage. |
| `AppPub.instance` | Instance bas niveau (`AppPubCore`), pour un rendu personnalisé. |

### Rendu personnalisé

```dart
final response = await AppPub.fetchBanner(placement: 'home_bottom');
if (response case final BannerFill banner) {
  // afficher banner.image.url, avec la mention « Pub »
  await AppPub.trackImpression(banner.token);   // quand c'est visible
  // au clic : ouvrir banner.clickUrl, puis
  await AppPub.trackClick(banner.token);
}
```

`trackImpression` et `trackClick` sont idempotents par jeton et ne lèvent jamais
d'erreur réseau. `fetchBanner` lève une `AppPubException` en cas de panne ou
d'erreur serveur, et renvoie `BannerNoFill` quand rien n'est à afficher.

---

## Développement

```bash
flutter pub get
flutter test          # 29 tests du cœur, avec transport simulé
flutter analyze
cd example && flutter run
```

Le cœur (`lib/src/core.dart`, `client.dart`, `storage.dart`, `types.dart`) n'a
aucune dépendance Flutter : c'est un portage ligne à ligne de
`sdk/react-native/src/core.ts`, la spécification de référence. Le stockage et le
transport HTTP y sont injectés.
