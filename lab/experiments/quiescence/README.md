# Étude contrôlée — quiescence V0.11.2

**Question primaire :** à budget de réflexion identique, la quiescence améliore-t-elle le score en match direct ?

Protocole fixé avant résultats. Aucun changement de méthode ni de seuils.

## Comparaison

| Paramètre | Temps égal (primaire) | Profondeur égale (secondaire) |
|---|---:|---:|
| Tirages indépendants | 1 000 | 1 000 autres |
| Parties par tirage | 2 | 2 |
| Total | 2 000 | 2 000 |
| Profondeur max | 25 | 5 |
| Budget par choix non forcé | 250 ms | 2 000 ms |
| IA A | Sans Q | Sans Q |
| IA B | Avec Q | Avec Q |

**Constantes :** petit réseau [582,32,1], poids identiques, moteur identique, deux mondes, recherche itérative, mêmes limites de nœuds.

- Pas de nouvel entraînement ni de modification de l'application.
- Budget primaire plus court que sur téléphone ; mesure du coût d'opportunité.
- Si P5 n'est pas atteint dans le protocole secondaire, déviation signalée.

## Appariement

```mermaid
flowchart TD
    A["Tirage initial indépendant"] --> B["Partie 1 : A vs B"]
    A --> C["Partie 2 : B vs A"]
    B --> D["Score moyen de la paire"]
    C --> D
    D --> E["Bootstrap des paires entières"]
```

- Même graine de partie et mêmes flux RNG par siège au sein de chaque paire.
- Ordre des deux matchs alterné ; trajectoires divergentes, états cachés non identiques à chaque décision.
- Graines fixées avant collecte ; plages distinctes par protocole.
- Pas d'arrêt anticipé ni de remplacement des parties perdues.
- 500 décisions maximum ; partie interrompue ≠ partie nulle.
- Partie inachevée : bornes pessimiste/optimiste sur toutes les parties ; pas de conclusion confirmatoire.

## Analyse statistique

| Indicateur | Méthode |
|---|---|
| Score B | (victoires + 0,5 × nulles) / parties terminées, par paire complète |
| Unité d'échantillonnage | Paire entière, pas partie individuelle |
| Intervalle de confiance | Bootstrap percentile à 95 % |
| Rééchantillonnages | 20 000 |
| Marge pratique | ±3 points autour de 50 % |

| Conclusion | Condition |
|---|---|
| Gain | Score ≥ 53 % ET borne basse > 50 % |
| Dégradation | Score ≤ 47 % ET borne haute < 50 % |
| Équivalence pratique | IC entier dans [47 %, 53 %] |
| Non concluant | Autres cas ou déviation du protocole |

Le protocole primaire est le seul critère de décision principal. Le seuil de gain ne prouve pas que le gain réel atteint 3 points.

## Mesures de calcul

- Profondeur moyenne achevée et taux de cible non atteinte.
- Retours de secours P0.
- Temps, nœuds, dépassements.
- Dénominateur : choix non forcés ; pas les décisions automatiques.

## Exécution

| Élément | Valeur |
|---|---:|
| Jobs | 16 |
| Shards par protocole | 8 |
| Paires par shard | 125 |
| Total | 4 000 parties |

- Agrégation : vérification des graines, camps et paires ; données par partie et rapport global.
- [Suivi GitHub Actions](https://github.com/Alewep/mindbug-training/actions/runs/51979448259).
- Mesures serveur, pas Android ; résultats limités au réseau, à la rotation et aux budgets testés.
