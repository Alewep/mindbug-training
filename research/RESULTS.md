# Laboratoire IA — résultats et provenance

> Généré par `python3 research/render_results.py`. Ne pas modifier les chiffres à la main.

Rotation observée V4 (32 cartes / 46 exemplaires) ; résultats internes, non Elo officiel. Les temps sont mesurés sur serveur.

## Générations indépendantes

| Modèle | Professeur | Recherche d'entraînement | Parties | Positions | Exactitude test | Log-loss | État |
|---|---|---|---:|---:|---:|---:|---|
| [minimax-g1-s](generations/minimax/g01/config.json) | H | MM-training-v1 P2 | 100 000 | 1 597 553 | 72,69 % | 0,5231 | Embarqué |
| [minimax-g1-l](generations/minimax/g01/config.json) | H | MM-training-v1 P2 | 100 000 | 1 597 553 | 72,63 % | 0,5246 | Embarqué |
| [minimax-g2-s](generations/minimax/g02/config.json) | minimax-g1-s | MM-v1 P5+Q | 100 000 | 1 599 822 | 70,98 % | 0,5343 | Embarqué |
| [minimax-g2-l](generations/minimax/g02/config.json) | minimax-g1-s | MM-v1 P5+Q | 100 000 | 1 599 822 | 71,10 % | 0,5321 | Embarqué |
| [ismcts-g1-s](generations/ismcts/g01/config.json) | H | IS-v2 P2 | 100 000 | 1 595 080 | 73,45 % | 0,5161 | Expérimental |
| [ismcts-g1-l](generations/ismcts/g01/config.json) | H | IS-v2 P2 | 100 000 | 1 595 080 | 73,82 % | 0,5104 | Expérimental |

Les exactitudes sont mesurées sur les jeux de test propres à chaque génération : elles ne suffisent pas à comparer leur force de jeu.

## Registre des expériences

| ID | Expérience | Volume | État | Rapport / source |
|---|---|---|---|---|
| EXP-001 | Minimax G1 : entraînement et tournoi | 100000 parties d'entraînement ; 1600 parties de tournoi | Terminé | [Archive + SHA-256](generations/minimax/g01/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/51897300812/artifacts/17893472647) |
| EXP-002 | Optimisation du moteur et de Minimax | 33 positions, AOT ; P4/P5 | Terminé | [Archive + SHA-256](experiments/EXP-002/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/51939287970/artifacts/17908309798) |
| EXP-003 | Quiescence : étude contrôlée | 4 000 parties | Terminé | [Archive + SHA-256](experiments/EXP-003/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/51979448259/artifacts/17928260735) |
| EXP-004 | Minimax G2 : entraînement et tournoi | 100000 parties d'entraînement ; 1600 parties de comparaison | Terminé | [Archive + SHA-256](generations/minimax/g02/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52015818540/artifacts/17953217062) |
| EXP-005 | Elo des évaluations Minimax | 24 000 parties | Terminé | [Archive + SHA-256](experiments/EXP-005/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52107079277/artifacts/17978840509) |
| EXP-006 | ISMCTS sans rollout contre Minimax G2-S | 1 200 parties | Terminé | [Archive + SHA-256](experiments/EXP-006/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52136921820/artifacts/17986539471) |
| EXP-007 | ISMCTS G1 : entraînement indépendant | 100 000 parties | Terminé | [Archive + SHA-256](generations/ismcts/g01/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52142932004/artifacts/17992104006) |
| EXP-008 | Tournoi croisé G1 : huit agents | 22 400 prévues | En file (instantané) | [Exécution](https://github.com/Alewep/mindbug-training/actions/runs/52161816464) |
| EXP-009 | ISMCTS G2 : entraînement indépendant | — | Prévu | — |
| EXP-010 | Capture tour 7 : G1/G2 à P5 | 24 reconstructions, 4 modèles × Q/non-Q | Terminé | [Archive + SHA-256](experiments/EXP-010/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52127864595/artifacts/17983940053) |
| EXP-011 | Capture tour 7 : horizons P1 à P9 | 960 analyses, 24 reconstructions | Terminé | [Archive + SHA-256](experiments/EXP-011/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52129811051/artifacts/17984790440) |
| EXP-012 | Drones olive : P15/P25 et résurrection | 48 analyses prévues | Terminé | [Archive + SHA-256](experiments/EXP-012/provenance.json) · [Source](https://github.com/Alewep/mindbug-training/actions/runs/52132386509/artifacts/17989067517) |

## Conclusions et limites des protocoles

- **EXP-001 :** Données observées V4 ; G1 historique.
- **EXP-002 :** Conserver les scores et les temps avant/après ; le rapport historique documente la mesure.
- **EXP-003 :** Temps égal 250 ms ; P5 nominal, écarts de protocole à signaler.
- **EXP-004 :** G1-S professeur ; 2 mondes, P5+Q, 10% aléatoire.
- **EXP-005 :** Échelles indépendantes P1/P1Q/P5/P5Q ; P5Q descriptif.
- **EXP-006 :** 50/250 ms et P5 nominal, Q activée ; même réseau G2-S.
- **EXP-007 :** H, P2 sans Q, 600 itérations, 15% aléatoire ; pas de promotion dans l'application.
- **EXP-008 :** État au moment de la migration ; le rapport reste à importer, 28 paires d'agents par protocole.
- **EXP-009 :** Professeur ISMCTS G1 à sélectionner après EXP-008 ; protocole non fixé.
- **EXP-010 :** Position reconstruite ; pas de conclusion sur une position réelle exacte.
- **EXP-011 :** Consulter les profondeurs effectivement terminées.
- **EXP-012 :** Succès du workflow ne garantit pas P25 ; seuls horizons terminés font foi ; ligne forcée conditionnelle.

### ISMCTS sans rollout face à Minimax, réseau G2-S commun

| Protocole | Victoires ISMCTS | Score ISMCTS | IC 95 % | Elo relatif |
|---|---:|---:|---|---:|
| time50 | 87/400 | 21,75 % | 18,00 % à 25,75 % | -222.4 |
| time250 | 91/400 | 22,75 % | 18,75 % à 27,00 % | -212.4 |
| depth5 | 92/400 | 23,00 % | 19,25 % à 27,00 % | -209.9 |

Le résultat concerne IS-v2 avec G2-S et Q, pas la force de la lignée ISMCTS-G1.

## Comparabilité

- Comparer les Elo seulement au sein d'un même protocole et d'une même échelle.
- Conserver les parties incomplètes, limites de profondeur, temps réellement mesurés et intervalles de confiance.
- Les rapports archivés et leurs empreintes sont la source de vérité ; un succès CI n'établit pas à lui seul un résultat scientifique.
- Les historiques détaillés antérieurs restent dans [RESULTS.md](../RESULTS.md).
