## 0.3.0

Installation simplifiée :

- `AppPub.start('ap_…')` : démarrage en une ligne, seule la clé SDK est demandée ;
- l'App ID et la clé REST de la régie sont intégrés au SDK (valeurs publiques) ;
  `AppPubConfig` les accepte encore, les applications existantes n'ont rien à changer ;
- tutoriel pas à pas : `TUTORIEL.md`.

## 0.2.0

Première version Flutter, alignée sur les SDK React Native et Swift 0.2.0 :

- `AppPub.configure`, `setReferral`, `clearReferral`, `setExternalUserId` ;
- widget `AdBanner` : chargement, impression à la visibilité, clic, rafraîchissement ;
- confirmation d'affichage groupée avec la demande de bannière suivante
  (une requête serveur par bannière), envoi au passage en arrière-plan ;
- file d'attente hors ligne de la télémétrie (50 événements, 3 essais) ;
- identifiant de terminal anonyme (UUID v4 local), persistant via shared_preferences.
