#!/usr/bin/env bash
# Run only on a trusted local machine, never in CI or a public Codespace.
set -euo pipefail
umask 077
REPO=Alewep/mindbug-training
KEY="${1:-$HOME/.mindbug-training-signing/mindbug-release.p12}"
command -v keytool >/dev/null
command -v gh >/dev/null
gh auth status
if [[ -e "$KEY" ]]; then
  echo "Clé existante conservée : $KEY"
else
  mkdir -p "$(dirname "$KEY")"
  echo "Choisis un mot de passe solide et conserve-le dans un gestionnaire."
  keytool -genkeypair -storetype PKCS12 -keystore "$KEY" -alias mindbug -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=Mindbug Training"
fi
read -r -s -p "Mot de passe de la clé : " RELEASE_PASSWORD
echo
export RELEASE_PASSWORD
trap 'unset RELEASE_PASSWORD' EXIT
keytool -list -storetype PKCS12 -keystore "$KEY" -storepass:env RELEASE_PASSWORD -alias mindbug >/dev/null
echo "Le script envoie la clé et son mot de passe dans les secrets chiffrés GitHub."
read -r -p "Confirmer la configuration pour $REPO (oui/non) : " CONFIRM
[[ "$CONFIRM" == "oui" ]] || exit 1
base64 < "$KEY" | tr -d '\r\n' | gh secret set ANDROID_RELEASE_KEYSTORE_B64 --repo "$REPO"
printf '%s' "$RELEASE_PASSWORD" | gh secret set ANDROID_RELEASE_PASSWORD --repo "$REPO"
echo "Secrets configurés. Sauvegarde hors ligne indispensable : $KEY"
echo "Relance ensuite le workflow Android sur la branche main depuis GitHub Actions."
