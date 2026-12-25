# Mises à jour Android V0.10.2

## Activation unique de la signature
Le dépôt est public. Ne jamais y déposer une clé, un mot de passe ou un fichier contenant leur encodage. La clé reste sous le contrôle du propriétaire. Le connecteur actuel ne dispose pas d'une action de création de secrets.

Sur un ordinateur de confiance disposant de Java (keytool), Git et GitHub CLI (gh), clonez le dépôt, connectez-vous avec gh auth login, puis lancez :

```bash
bash tool/setup_release_key.sh
```

Le script crée ou réutilise une clé PKCS12 avec alias mindbug, et configure les deux secrets chiffrés ANDROID_RELEASE_KEYSTORE_B64 et ANDROID_RELEASE_PASSWORD. Sauvegarder la clé et son mot de passe hors ligne. Ne jamais les remplacer en cours de vie du paquet. Pour une configuration manuelle, encoder le fichier PKCS12 en base64 sans saut de ligne et saisir les deux secrets dans Settings > Secrets and variables > Actions. Ne jamais les envoyer dans le chat.

Relancer le workflow Android APK (test et publication) sur main. Sans les secrets, seuls les artefacts de test sont générés, aucune Release n'est publiée. Après tests, la Release contient l'APK signée et update.json (taille, SHA-256, paquet, versionCode, notes). Le numéro de build augmente avec le numéro de workflow. Chaque Release possède un tag immuable version-build.

## Installation initiale
Télécharger Mindbug-Training.apk depuis https://github.com/Alewep/mindbug-training/releases/latest lorsque la Release existe. Les anciennes APK de test utilisent potentiellement une autre signature : exporter d'abord les données JSON depuis Rotations, puis désinstaller si Android refuse la mise à jour. Réinstaller une seule fois la version signée permanente, puis réimporter les données si nécessaire. Les préférences et autres données locales non exportées peuvent être perdues lors de cette migration.

## Mise à jour intégrée
Au lancement (option désactivable), l'application vérifie la dernière Release via HTTPS. Depuis le bouton Mises à jour, lancer une vérification manuelle et télécharger. Le téléchargement est limité en taille et peut être limité au Wi-Fi. Le paquet, versionCode croissant, certificat de signature identique et SHA-256 sont vérifiés avant d'ouvrir l'installateur Android. L'utilisateur doit autoriser cette source et confirmer l'installation ; pas d'installation silencieuse. Les données restent accessibles hors ligne. Les rotations/catalogue sont actualisés séparément.

## Limites
Pas de clé permanente configurée tant que le propriétaire n'a pas exécuté cette procédure. Les APK de test ne constituent pas une chaîne de mises à jour signée garantie. Vérification SHA-256 liée à la Release HTTPS ; la confiance forte repose sur la signature Android et l'installateur. Le test réel de téléchargement, autorisation et installation d'une version suivante doit être effectué sur téléphone après publication de deux versions signées.
