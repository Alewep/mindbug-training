# Mises à jour Android

## 1. Configurer la signature (une fois)

**Prérequis :** appareil de confiance, Java (keytool), Git et GitHub CLI.

```bash
git clone https://github.com/Alewep/mindbug-training.git
cd mindbug-training
gh auth login
bash scripts/android/setup_release_key.sh
```

| Secret GitHub Actions | Contenu |
|---|---|
| `ANDROID_RELEASE_KEYSTORE_B64` | Clé PKCS12 encodée en base64, sans saut de ligne |
| `ANDROID_RELEASE_PASSWORD` | Mot de passe de la clé |

- Alias de signature : `mindbug`.
- Le script crée ou réutilise la clé et envoie les secrets chiffrés.
- Configuration manuelle possible : Settings → Secrets and variables → Actions.
- Sauvegarder la clé et le mot de passe hors ligne.
- Ne jamais les publier dans Git, les logs ou un chat.
- Ne pas remplacer la clé pendant la vie du paquet.

## 2. Publier

```mermaid
flowchart TD
    A["GitHub Actions : Android APK"] --> B["Analyse, tests et compilation"]
    B --> C{"Secrets configurés ?"}
    C -->|Non| D["Artefact de test uniquement"]
    C -->|Oui| E["APK signée + update.json"]
    E --> F["Release GitHub"]
```

- [Workflow Android](https://github.com/Alewep/mindbug-training/actions/workflows/android.yml) → Run workflow → main.
- [Dernière Release](https://github.com/Alewep/mindbug-training/releases/latest) : `Mindbug-Training.apk` et `update.json`.
- Tag immuable version-build ; numéro de build croissant avec le workflow.

## 3. Installer la première Release

| Situation | Action |
|---|---|
| Signature identique | Installer par-dessus |
| Signature de test différente | Exporter les rotations JSON, désinstaller puis installer la Release |
| Migration | Réimporter les données exportées |

Les préférences et autres données locales non exportées peuvent être perdues lors d'une désinstallation.

## 4. Utiliser les mises à jour intégrées

```mermaid
flowchart TD
    A["Lancement ou recherche manuelle"] --> B["Vérification HTTPS"]
    B --> C{"Version plus récente ?"}
    C -->|Non| D["Rien à installer"]
    C -->|Oui| E["Télécharger"]
    E --> F["Contrôler APK"]
    F --> G["Confirmation Android"]
    G --> H["Installation"]
```

| Réglage | Défaut |
|---|---|
| Vérification au lancement | Activée |
| Téléchargement APK en Wi-Fi | Activé |
| Catalogue et rotations automatiques | Activés |

**Contrôles :** taille, SHA-256, paquet, versionCode croissant, certificat identique.

## Limites

- Installation silencieuse impossible : autorisation de la source et confirmation Android.
- Jeu hors ligne ; données et APK mises à jour séparément.
- APK de test : signature persistante non garantie.
- SHA-256 lié à la Release HTTPS ; la confiance repose sur la signature Android.
- Validation réelle : installer deux Releases successives sur téléphone.
