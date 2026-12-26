# Mindbug Training

Application Android Flutter non officielle. V0.10.9 expérimentale : catalogue, rotations JSON, parties locales, Minimax et IA à information cachée.

Interface combat : plateau unique adaptatif, rangées stables de cinq cartes visibles, défilement horizontal indépendant au-delà, sélection directe des cartes puis confirmation contextuelle, carte Mindbug en superposition temporaire au centre, sans déplacement du plateau, collision des créatures avec recul et fondu des destructions, sons synthétiques synchronisés et désactivables. Le nombre de cartes ne change pas leur taille ; toucher une carte affiche son texte et ses actions sans zoom.

**Important :** catalogue expérimental révision 4 : 32 créatures / 46 exemplaires observés, les 32 mécaniques sont implémentées. La rotation n'est pas certifiée complète ; les textes et interactions restent à confronter à Mindbug Online. Le laboratoire V4 entraîne deux réseaux neufs sur 100 000 parties terminées avec les 32 cartes et 46 exemplaires observés. Les poids compatibles sont embarqués après validation du workflow, jamais simulés. Le menu permet de choisir évaluation heuristique, réseau léger ou profond, puis jeu direct, recherche échantillonnée, Minimax ou ISMCTS ; le mode aléatoire constitue une référence. Les anciens modèles V2 restent historiques. Le catalogue actif est `data/cards/catalog.json`, les rotations sont dans `data/rotations/`. Les IDs anglais stables sont reliés aux anciens IDs par `data/cards/legacy_ids.json`. Choix FR/EN dans la barre supérieure, sauvegardé localement. Les noms anglais sont des traductions provisoires tant que non confirmés sur les cartes officielles. Le manifeste v2 exige l’APK V0.10.4 ou ultérieure. L'éditeur, l'analyse détaillée des coups et les puzzles restent prévus après V0.10.

[Roadmap](ROADMAP.md) · [Architecture](ARCHITECTURE.md) · [Design](DESIGN.md)

APK : [GitHub Actions](https://github.com/Alewep/mindbug-training/actions). Télécharger le ZIP du workflow réussi puis installer l'APK. Une clé de test persistante (secret ANDROID_DEBUG_KEYSTORE_B64) est requise pour garantir les mises à jour sans désinstallation.


## Mises à jour intégrées
Voir [UPDATES.md](UPDATES.md) pour configurer la signature permanente et les publications automatiques. APK signées : [Releases](https://github.com/Alewep/mindbug-training/releases). Les artefacts de test restent dans Actions.

## Recherche optimisée (V0.10.8)

Les réseaux V4 existants sont conservés sans réentraînement. Les simulations n'enregistrent plus de journal ni d'événements visuels ; l'évaluation neuronale accumule directement les caractéristiques non nulles et réutilise ses buffers. La recherche échantillonnée utilise deux mondes indépendants, des tables de transposition exactes et des coupures alpha-bêta, sans supprimer arbitrairement de coups. Le menu compact propose les architectures réelles entre crochets, une profondeur éditable de 1 à 25 (horizon ISMCTS de 2 à 25) et un temps maximal de 1 à 60 s. Par défaut : petit réseau, profondeur 5, 2 s. Le journal indique la profondeur réellement terminée, les nœuds explorés et le temps de calcul. Une profondeur cible n'est jamais garantie dans le budget. Les APK de test sont désormais compilées en Release AOT avec la signature de test ; elles ne sont pas publiées comme Releases officielles. Le workflow search-benchmark compare les versions V0.10.7 et V0.10.9 en AOT sur les mêmes positions et les mêmes modèles, sans relancer l'entraînement.

## Interface V0.10.9

Deux listes déroulantes (mode et réseau), deux champs numériques avec validation et un bouton Jouer. Les paramètres inutiles sont masqués en jeu local et aléatoire. Le plateau conserve cinq emplacements fixes par rangée et agrandit les cartes verticalement lorsque l'écran le permet. Compteurs compacts, un seul bandeau d'action, détails des cartes sur appui long, journal intégral disponible. Le Mindbug reste une superposition temporaire. Aucun changement de règles ni de poids.
