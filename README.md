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

## V0.11.0 — Analyse et revue de partie

Le mode Analyse est un interrupteur dans la configuration d’une partie contre l’IA, désactivé par défaut et non modifiable pendant le combat. Il ne dispose plus d’une entrée séparée à l’accueil. Les cartes indiquent le meilleur gain estimé parmi les actions qui les concernent ; les boutons indiquent le gain de l’action sélectionnée, et l’icône graphique ouvre la liste complète. Les valeurs sont des points de probabilité estimée de victoire avec le réseau (ou un indice heuristique 0–100 sans modèle), non des probabilités calibrées. Toutes les actions d’une position sont comparées sur les mêmes quatre mondes échantillonnés et à la même profondeur entièrement terminée. L’analyse tourne dans un isolate annulable, sans lire les identités des cartes cachées réelles.

Après toute partie contre l’IA, avec ou sans assistance, le bouton Revoir la partie ouvre une revue des décisions non forcées du joueur : écart au meilleur coup, classement des erreurs, position originale et toutes les alternatives légales. La revue réutilise les évaluations déjà obtenues en jeu et calcule les autres progressivement (profondeur maximale 5, budget maximal 2 s par position ; joueur aléatoire : profondeur 4). Les positions sont conservées en mémoire pour la partie en cours, sans historique persistant. Le moteur de règles et les poids entraînés sont inchangés.

## V0.11.1 — Revue guidée

Résumé des cinq classes (brillant, meilleur, bon, erreur, gaffe) puis revue chronologique des décisions non forcées du joueur. Navigation première/précédente/suivante/dernière, plateau d'origine, comparaison du coup joué et du meilleur, surbrillance du meilleur et liste des alternatives. La classification utilise l'écart estimé au meilleur : ≤ 0,5 point meilleur, > 0,5 et < 5 bon, ≥ 5 et < 20 erreur, ≥ 20 gaffe. Brillant : meilleur, réseau neuronal, profondeur ≥ 3, au moins quatre mondes, amélioration estimée ≥ 8 points sur une position initialement ≤ 85 %, avance ≥ 10 points sur toutes les alternatives et au moins une alternative préférée à P1 de ≥ 5 points. Critères expérimentaux, pas une preuve tactique ni les critères propriétaires Chess.com. Les informations cachées réelles ne sont pas consultées. Revue en mémoire uniquement.
