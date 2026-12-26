# Mindbug Training

Application Android Flutter non officielle. V0.10.7 expérimentale : catalogue, rotations JSON, parties locales, Minimax et IA à information cachée.

Interface combat : plateau unique adaptatif, rangées stables de cinq cartes visibles, défilement horizontal indépendant au-delà, sélection directe des cartes puis confirmation contextuelle, carte Mindbug en superposition temporaire au centre, sans déplacement du plateau, collision des créatures avec recul et fondu des destructions, sons synthétiques synchronisés et désactivables. Le nombre de cartes ne change pas leur taille ; toucher une carte affiche son texte et ses actions sans zoom.

**Important :** catalogue expérimental révision 4 : 32 créatures / 46 exemplaires observés, les 32 mécaniques sont implémentées. La rotation n'est pas certifiée complète ; les textes et interactions restent à confronter à Mindbug Online. Le laboratoire V4 entraîne deux réseaux neufs sur 100 000 parties terminées avec les 32 cartes et 46 exemplaires observés. Les poids compatibles sont embarqués après validation du workflow, jamais simulés. Le menu permet de choisir évaluation heuristique, réseau léger ou profond, puis jeu direct, recherche échantillonnée, Minimax ou ISMCTS ; le mode aléatoire constitue une référence. Les anciens modèles V2 restent historiques. Le catalogue actif est `data/cards/catalog.json`, les rotations sont dans `data/rotations/`. Les IDs anglais stables sont reliés aux anciens IDs par `data/cards/legacy_ids.json`. Choix FR/EN dans la barre supérieure, sauvegardé localement. Les noms anglais sont des traductions provisoires tant que non confirmés sur les cartes officielles. Le manifeste v2 exige l’APK V0.10.4 ou ultérieure. L'éditeur, l'analyse détaillée des coups et les puzzles restent prévus après V0.10.

[Roadmap](ROADMAP.md) · [Architecture](ARCHITECTURE.md) · [Design](DESIGN.md)

APK : [GitHub Actions](https://github.com/Alewep/mindbug-training/actions). Télécharger le ZIP du workflow réussi puis installer l'APK. Une clé de test persistante (secret ANDROID_DEBUG_KEYSTORE_B64) est requise pour garantir les mises à jour sans désinstallation.


## Mises à jour intégrées
Voir [UPDATES.md](UPDATES.md) pour configurer la signature permanente et les publications automatiques. APK signées : [Releases](https://github.com/Alewep/mindbug-training/releases). Les artefacts de test restent dans Actions.
