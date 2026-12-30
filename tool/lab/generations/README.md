# Laboratoire IA — générations et protocole commun

Ce dossier est le point d'entrée des nouvelles expériences. Les anciens scripts et résultats restent à leur emplacement pour garantir leur reproductibilité. Ne pas modifier main ni promouvoir automatiquement un modèle.

## Registre

Chaque génération entraînée a un identifiant stable, un parent, un enseignant, un schéma d'encodage, une architecture et une recherche. Les changements de recherche sans entraînement sont des études, pas des générations. Voir [registry.json](registry.json).

| Génération | Encodage | Réseau | Recherche |
|---|---|---|---|
| MM-G1/G2 | Agrégation V4, 582 | MLP Value S/L | Minimax échantillonné |
| IS-G1 | Agrégation V4, 582 | MLP Value S/L | ISMCTS UCT |
| IS-G2 | Point par carte + pile GRU | Value + Policy | ISMCTS PUCT |

IS-G2 apprend de IS-G1-S, pas du Minimax. Le statut préparé n'est pas un résultat d'entraînement. Les études PUCT Extra2 / reuse-world restent des comparaisons de recherche.

## Contrat expérimental lab-v1

[protocol.json](protocol.json) est lu par la génération, le tournoi et le validateur Python. Les fichiers catalog/rotation sont vérifiés par SHA de blob Git. Les mêmes paramètres sont obligatoires pour les nouvelles générations de cette lignée ; tout changement nécessite une version de protocole et un recalcul des références. Les historiques ne sont pas réécrits rétroactivement.

| Paramètre | Valeur |
|---|---|
| Données | V4, online_capture, 32 types / 46 exemplaires |
| Volume | 100 000 parties terminées, 40 × 2 500 |
| Échantillons | 16 positions maximum par partie |
| Split | ID de partie, 2/3 - 5/6 (66 667 / 16 667 / 16 666) |
| Seeds de génération | 20261227 + shard × 10000 + tentative |
| Exploration | 15 % |
| Limite partie | 500 décisions; remplacer les parties incomplètes et compter les abandons |
| Génération | P2, 600 itérations par choix non forcé, sans limite de temps ni Q |
| Évaluation budget fixe | P2, 600 itérations, sans horloge |
| Évaluation temps fixe | P25 maximum, 50 ms, plafond 1 000 000 itérations/nœuds |
| Seeds tournoi | 1880000000 + paire × 7919 (indépendantes du train) |
| Match | 200 paires, 400 parties, places inversées |
| Exécution | Linux GitHub Actions, Flutter 3.32.8, sans Q |

Les budgets fixe en itérations et fixe en temps sont distincts: le premier mesure à nombre de simulations identique, le second à temps identique. Un modèle lent peut effectuer moins de simulations. Les anciennes études n'utilisaient pas nécessairement le même protocole, et on ne compare pas directement leurs Elo.

Même jeu, même recette, même seeds de distribution, mêmes partitions, mais pas les mêmes positions de self-play quand le professeur change : les décisions changent, et les parties abandonnées peuvent décaler les seeds des parties terminées. IS-G1 historique utilisait une perspective aléatoire; IS-G2 utilise le joueur décisionnaire pour Policy. Les cibles visites n'existaient pas dans le dataset historique IS-G1. Pour isoler strictement une architecture, réutiliser les mêmes données brutes d'une génération, avec le même professeur et les mêmes cibles ; le présent pipeline ne produit pas encore un corpus brut réencodable pour toutes les architectures. Ne pas prétendre avoir isolé l'effet de l'architecture seule.

## Chaîne obligatoire

```mermaid
flowchart TD
 A["Protocole + registre + parent figé"] --> B["Smoke : 60 parties + entraînement + parité Dart"]
 B --> C["Génération 100 000 parties"]
 C --> D["Train + validation + test"]
 D --> E["Export poids et parité Dart"]
 E --> F["Tournoi parent + ablations, deux budgets"]
 F --> G["Rapport, métriques, artefacts"]
 G --> H["Décision humaine : conserver ou promouvoir"]
```

Pas de promotion ni déclaration de progression avant rapport complet. Les poids intermédiaires peuvent être disponibles avant le rapport, mais ne sont pas un modèle validé. Le tournoi mesure wins/loss/draw/capped, score par paire avec IC 95% approximatif, différence Elo descriptive, temps réel, itérations, profondeur atteinte, fallbacks et dépassements de budget. Les parties interrompues ne sont pas des défaites ; les paires incomplètes sont exclues du score et comptabilisées.

## Comparaisons IS-G2

Chaque confrontation est jouée sous les deux budgets. 5 × 2 × 400 = 4 000 parties.

| A | B | Mesure |
|---|---|---|
| IS-G2 PUCT | IS-G1 UCT | Gain global vs parent |
| IS-G2 PUCT uniforme | IS-G1 UCT | Contrôle sans Policy apprise |
| IS-G2 PUCT | IS-G2 PUCT uniforme | Apport de Policy |
| IS-G2 UCT | IS-G1 UCT | Réseau Value/entraînement à recherche identique |
| IS-G2 PUCT | IS-G2 UCT | Recherche PUCT vs UCT à Value identique |

Le même seed, les mêmes cartes initiales et la permutation de sièges s'appliquent à chaque paire. Les seeds sont communs entre confrontations et budgets. Le temps inclut la création de l'observation et la recherche; l'horloge interne de recherche démarre après observation, identiquement pour tous les agents.

## Lancement volontaire

Le workflow IS-G2 ne démarre plus à chaque modification du code. Pour démarrer une expérience, déclencher explicitement le workflow (si présent sur la branche par défaut) ou créer/modifier le fichier dédié `tool/lab/generations/launch.json` sur la branche IS-G2, avec un identifiant de run. Un lancement sur la même branche annule les anciens runs partageant le groupe de concurrence. Les anciens workflows historiques sont conservés sans changement. Le prochain modèle doit avoir un parent explicite, un adaptateur de recherche, un schéma et un workflow avec tournoi obligatoire.

## Fichiers

- protocol.json : paramètres et empreintes des données.
- registry.json : filiation, encodage, architecture, recherche, artefacts.
- protocol.dart : chargement commun.
- prepare.py : validation et matrices de jobs.
- tournament.dart : moteur de comparaison commun, adaptateurs actuels G1/G2.
- report.py : agrégation et vérification de toutes les paires.
- [IS-G2 architecture et entraînement](../../ismcts_point_g2/README.md).

Artefacts : point-g2-model (poids, métriques, exemples de parité), IS-G2-vs-IS-G1-report (rapport de tournoi). Les poids parents sont téléchargés avec un run ID et une empreinte vérifiée, pas par un alias flottant.
