# Résultats expérimentaux — historique

> Nouvelle entrée : [tableau de bord du laboratoire](research/RESULTS.md) · [registre JSON](research/registry.json). Ce document conserve les résultats historiques.

**Périmètre :** rotation V4 observée, 32 créatures / 46 exemplaires. Mesures sur serveur, non sur téléphone.

## 1. Réseaux neuronaux — V0.10.7

| Indicateur | Petit réseau | Réseau profond |
|---|---:|---:|
| Architecture | 582 → 32 → 1 | 582 → 128 → 64 → 32 → 1 |
| Paramètres | 18 689 | 84 993 |
| Exactitude test | 72,69 % | 72,63 % |
| Log-loss test | 0,5231 | 0,5246 |
| Brier test | 0,1765 | 0,1772 |

- 100 000 parties terminées ; 1 597 553 positions.
- Référence constante : log-loss 0,6931.
- [Entraînement et tournoi](https://github.com/Alewep/mindbug-training/actions/runs/51897300812).

### Tournoi de référence

200 parties par confrontation ; inversion des camps.

| IA A | IA B | Victoires A / B |
|---|---|---:|
| Heuristique P2 | Aléatoire | 190 / 10 |
| Petit direct | Heuristique P2 | 171 / 29 |
| Profond direct | Heuristique P2 | 177 / 23 |
| Petit P2 | Heuristique P2 | 180 / 20 |
| Profond P2 | Heuristique P2 | 179 / 21 |
| Profond P2 | Petit P2 | 100 / 100 |
| Petit P2 | Petit direct | 150 / 50 |
| Profond P2 | Profond direct | 145 / 55 |

Elo interne ajusté conjointement, référence aléatoire = 0 ; pas un Elo officiel.

| IA | Elo interne |
|---|---:|
| Aléatoire | 0 |
| Heuristique P2 | 512 |
| Petit direct | 786 |
| Profond direct | 814 |
| Petit P2 | 953 |
| Profond P2 | 954 |

## 2. Optimisation — V0.10.8

33 positions identiques, compilation AOT, budget 2 s ; toutes les profondeurs atteintes.

| Réseau | Profondeur | Avant (médiane) | Après (médiane) | Accélération appariée |
|---|---:|---:|---:|---:|
| Petit | 4 | 11,436 ms | 3,485 ms | ×2,79 |
| Petit | 5 | 38,812 ms | 10,033 ms | ×3,25 |
| Profond | 4 | 16,396 ms | 6,441 ms | ×2,14 |
| Profond | 5 | 55,886 ms | 17,642 ms | ×2,63 |

- Scores de recherche équivalents à 10⁻⁸ près.
- [Benchmark](https://github.com/Alewep/mindbug-training/actions/runs/51939287970).

## 3. Quiescence — V0.11.2

### Étude exploratoire : 80 parties

| Mode | Victoires | Score |
|---|---:|---:|
| Sans Q | 42 | 52,5 % |
| Avec Q | 38 | 47,5 % |

- Petit réseau ; P3 ; 150 ms par décision ; 40 paires.
- Aucune partie nulle ou inachevée.
- Aucun gain de force établi.

### Temps de recherche

33 positions ; petit réseau ; toutes les profondeurs atteintes.

| Profondeur | Sans Q | Avec Q | Surcoût médian |
|---|---:|---:|---:|
| P1 | 0,092 ms | 0,399 ms | ×4,3 |
| P3 | 0,961 ms | 10,041 ms | ×10,4 |
| P5 | 10,353 ms | 49,523 ms | ×4,8 |

[Benchmark exploratoire](https://github.com/Alewep/mindbug-training/actions/runs/51977531132).

### Capture du tour 7

24 reconstructions plausibles ; P5 ; quatre mondes ; 2 s max par position.

| Action | Sans Q | Avec Q |
|---|---:|---:|
| Gardien de la pêche | 63,54 % | 65,11 % |
| Chou-fleur bionique | 61,70 % | 63,88 % |
| Moine cannelle | 58,37 % | 60,96 % |
| Sentinelle de la Grappetrice | 53,87 % | 56,77 % |
| Huitième jardinier | 47,27 % | 47,31 % |
| Attaquer : Drones olive | 45,80 % | 45,80 % |

- Meilleur coup modifié : 5/24.
- Temps médian : 35 ms → 161,5 ms.
- Sixième carte de la main et deux cartes de défausse inconnues : position exacte non reproduite.
- [Benchmark capture](https://github.com/Alewep/mindbug-training/actions/runs/51978221217).

### Étude contrôlée : 4 000 parties

| Protocole | Parties | Budget | Profondeur |
|---|---:|---:|---:|
| Temps égal (primaire) | 2 000 | 250 ms | 25 max |
| Profondeur égale | 2 000 | 2 s | 5 |

Résultats à récupérer après achèvement et validation de l'agrégation.

[Protocole](tool/QUIESCENCE_STUDY.md) · [Exécution](https://github.com/Alewep/mindbug-training/actions/runs/51979448259).

## 4. Génération 2 — MLP-G2

| Modèle | Architecture | Entraînement |
|---|---|---|
| MLP-G1-S | 582 → 32 → 1 | Heuristique P2 |
| MLP-G1-L | 582 → 128 → 64 → 32 → 1 | Heuristique P2 |
| MLP-G2-S | 582 → 32 → 1 | Réseau G1-S, P5 + Q |
| MLP-G2-L | 582 → 128 → 64 → 32 → 1 | Réseau G1-S, P5 + Q |

100 000 parties terminées, 1 599 822 positions. Comparaisons face à G1 de même architecture, 400 parties chacune, P5, 2 s.

| Modèle | Sans Q | Avec Q |
|---|---:|---:|
| MLP-G2-S | 74 % (296/400) | 77,25 % (309/400) |
| MLP-G2-L | 72,5 % (290/400) | 75,75 % (303/400) |

[Rapport génération 2](https://github.com/Alewep/mindbug-training/actions/runs/52015818540/artifacts/17953217062).

## 5. Tournoi des évaluations — 24 000 parties

Minimax échantillonné, deux mondes, 400 parties par confrontation, sans limite de temps par décision. Elo Bradley–Terry régularisé, hasard = 0, échelles séparées par configuration.

| Modèle | P1 | P1+Q | P5 | P5+Q* |
|---|---:|---:|---:|---:|
| MLP-G2-S | 641 | 902 | 1080 | 1189 |
| MLP-G2-L | 668 | 927 | 1098 | 1179 |
| MLP-G1-L | 681 | 819 | 927 | 966 |
| MLP-G1-S | 668 | 813 | 917 | 981 |
| H | 323 | 543 | 705 | 743 |
| Aléatoire | 0 | 0 | 0 | 0 |

*P5+Q descriptif : 47 recherches sous P5, plafond de sécurité du moteur. Autres configurations intégralement à profondeur fixe. Toutes les parties terminées. Écart G2-S / G2-L non concluant à P5+Q ; G2-S présélectionné sur son Elo nominal et sa rapidité. Aucune preuve de supériorité de Q à temps égal.

[Rapport complet](https://github.com/Alewep/mindbug-training/actions/runs/52107079277/artifacts/17978840509).
