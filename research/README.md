# Laboratoire IA Mindbug

[Tableau de bord](RESULTS.md) · [Registre JSON](registry.json) · [Application](../README.md)

Le laboratoire est distinct de l'APK. Une génération désigne un cycle d'apprentissage propre à une famille ; une version d'algorithme désigne une implémentation de recherche. Elles évoluent indépendamment.

```mermaid
flowchart TD
    H["G0 : H"] --> M1["Minimax G1 S/L"]
    H --> I1["ISMCTS G1 S/L"]
    M1 --> M2["Minimax G2 S/L"]
    I1 -. "À valider par tournoi croisé" .-> I2["ISMCTS G2 S/L"]
    M2 -.-> M3["Minimax G3 S/L"]
```

## Emplacements

| Dossier | Rôle |
|---|---|
| `training/common/` | Entraînement supervisé MLP partagé |
| `training/minimax_g1/`, `minimax_g2/`, `ismcts_g1/` | Génération des parties et fusion |
| `generations/<famille>/gNN/` | Configurations, métriques, provenance ; poids non embarqués |
| `benchmarks/` | Programmes de tournoi et d'agrégation |
| `experiments/EXP-NNN/` | Rapports expérimentaux archivés |
| `positions/` | Cas tactiques et sources exactes |
| `registry.json` | Identifiants, versions, dépendances, sources et états |
| `../assets/models/` | Poids embarqués, IDs historiques stables |

Les poids Minimax déjà embarqués ne sont pas dupliqués. Les poids ISMCTS G1 restent hors de l'APK. Les noms historiques `small`, `deep`, `mlp-g2-s`, `mlp-g2-l` sont des alias de chargement, pas des noms scientifiques. Le registre conserve les deux.

## Reproduire

Exécuter depuis la racine du dépôt, Flutter 3.32.8, Dart, Python 3 et NumPy.

```bash
flutter pub get
dart compile exe research/training/minimax_g1/generate.dart -o /tmp/generate
/tmp/generate 50
OPENBLAS_NUM_THREADS=2 python3 research/training/common/train.py
# ISMCTS G1, smoke (60 parties), sans modifier les poids publiés
dart compile exe research/training/ismcts_g1/generate.dart -o /tmp/ismcts-generate
/tmp/ismcts-generate 0 smoke
# Tournoi croisé, seulement après archivage des poids ISMCTS
dart compile exe research/benchmarks/g1_cross/play.dart -o /tmp/cross
/tmp/cross 0 smoke
```

Ces commandes produisent des données locales dans les répertoires historiques de sortie ; isoler ou nettoyer les sorties avant une nouvelle expérience. Les workflows de référence, figés dans les commits et exécutions du registre, restent les sources des paramètres exacts. Les commandes historiques sous `tool/` restent compatibles.

## Nouvelle expérience

1. Créer une branche `exp/<sujet>` ; réserver un ID EXP unique dans le registre.
2. Figer l'hypothèse, le commit de référence, la rotation, les graines, le nombre de parties, le budget et les critères de validité.
3. Enregistrer les sorties JSON brutes, les écarts de protocole et les intervalles appariés par distribution.
4. Mettre à jour le statut et les références d'artefact dans le registre ; conserver même les résultats négatifs.
5. Importer les rapports et vérifier leur provenance ; régénérer le tableau de bord.
6. Promouvoir un réseau dans l'application par une modification distincte, après validation de la force et de la compatibilité.

```bash
# Authentification gh requise pour l'import ; aucun secret dans Git.
python3 research/archive.py --only EXP-007
python3 research/validate.py
python3 research/render_results.py
```

Les archives sont immuables par ID d'expérience. Une relance dont le résultat change reçoit un nouvel ID. Les gros jeux de données bruts ne sont pas stockés dans Git : conserver leurs références et empreintes lorsque disponibles, avec le code et les graines. Les résultats d'Elo de pools ou budgets différents ne sont pas comparables directement. La migration initiale conserve les résultats et le code ; elle ne change pas le mode IA par défaut.
