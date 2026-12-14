# Installer AppPub dans une app Flutter — 5 minutes

AppPub affiche dans votre app une bannière vers les apps d'autres développeurs,
et la vôtre apparaît chez eux. Un seul code pour iOS et Android.

**Il vous faut :** Flutter 3.19 ou plus, Dart 3.3 ou plus.

---

## Étape 1 — Créer votre app sur apppub.fr (2 min)

1. Allez sur **https://apppub.fr** et créez votre compte (*Inscription*).
2. Dans **Mon compte**, cliquez **Activer le compte éditeur**.
3. Dans **Mes applications**, cliquez **Ajouter une application**. Si votre
   app existe sur les deux stores, créez-en une pour iOS et une pour Android :
   chacune a sa clé, et ses statistiques séparées.
4. Ouvrez la fiche de l'app et copiez la **clé SDK**. Elle commence par `ap_`.

Un emplacement `home_bottom` est créé d'office. Vous pourrez en ajouter d'autres
depuis la même fiche.

> La clé SDK n'est pas un secret : elle peut vivre dans votre code et dans Git.

---

## Étape 2 — Ajouter le paquet (1 min)

Dans le `pubspec.yaml` de votre app :

```yaml
dependencies:
  apppub:
    git:
      url: https://github.com/AlexPestre/apppub-flutter
      ref: v0.3.0
```

Puis :

```bash
flutter pub get
```

Aucun réglage natif à faire : ni Info.plist, ni AndroidManifest (la permission
Internet est déjà présente dans toute app Flutter publiée).

---

## Étape 3 — Démarrer AppPub (1 ligne)

Dans `main.dart` :

```dart
import 'package:apppub/apppub.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPub.start('ap_VOTRE_CLE');
  runApp(const MonApp());
}
```

Avec deux clés (iOS et Android) :

```dart
import 'dart:io' show Platform;

await AppPub.start(Platform.isIOS ? 'ap_CLE_IOS' : 'ap_CLE_ANDROID');
```

---

## Étape 4 — Afficher la bannière (1 ligne)

Là où elle doit apparaître, avec la clé d'emplacement de votre fiche :

```dart
Column(
  children: [
    const Expanded(child: MonContenu()),
    const AdBanner(placement: 'home_bottom'),
  ],
)
```

Sans campagne disponible, la bannière se masque et ne laisse pas de trou :
votre mise en page doit fonctionner avec ou sans elle.

---

## Étape 5 — Vérifier que ça marche (1 min)

1. Remplacez temporairement la ligne de l'étape 3 par :
   ```dart
   await AppPub.start('ap_VOTRE_CLE', debug: true);
   ```
2. Lancez l'app (`flutter run`) et regardez la console :
   - `"fill":true` → une bannière est servie, tout fonctionne ;
   - `"fill":false` avec `no_eligible_campaign` → l'installation est bonne, mais aucune campagne
     ne vise encore votre app ;
   - `Application désactivée` → votre app attend la validation de la régie
     (quelques heures en général) ;
   - `Application inconnue` → la clé SDK est mal copiée.
3. Retirez `debug: true` avant de publier.

Une impression n'est comptée que si la bannière reste visible une seconde,
app au premier plan. Les statistiques apparaissent dans la fiche de l'app sur
apppub.fr.

---

## Pour aller plus loin

- **Parrainage :** passez l'identifiant de l'utilisateur pour que les clics
  portent son code :
  ```dart
  await AppPub.start('ap_VOTRE_CLE', userId: utilisateur.id);
  await AppPub.setReferral(codeDeParrainage);
  ```
- **Ciblage par version :** `AppPub.start('ap_…', appVersion: '2.1.0')`.
- **Plusieurs emplacements :** créez-les sur apppub.fr (`game_end`, `menu`…)
  et utilisez leur clé dans `AdBanner(placement: …)`.
- **Pubs existantes :** AppPub cohabite avec AdMob ou toute autre régie. Placez
  la bannière AppPub sur un autre écran, ou affichez-la quand votre régie n'a
  rien à servir.

La référence complète est dans le [README](README.md).

**Une question ?** alexandre@letsgrowapps.com, ou le Discord :
https://letsgrowapps.com/discord
