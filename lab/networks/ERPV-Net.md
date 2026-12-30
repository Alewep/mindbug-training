# ERPV-Net

**Entity-Relational Policy-Value Network** · IS-G2 · expérimental

## Architecture

```mermaid
flowchart TD
 C["Entités observables N × 30"] --> E["Entity Encoder 30 → 32"]
 E --> P["Max + Sum · 64"]
 E --> A["Action Encoder 74 → 32"]
 Q["Pile de tâches"] --> A
 A --> T["Contexte de tâche 88 → 32"]
 T --> R["GRU · 16"]
 G["Global · 11"] --> H["Contexte 91 → 64"]
 P --> H
 R --> H
 H --> V["Value 64 → 32 → 1"]
 L["Action légale · source/cible/type"] --> A
 A --> S["Atom / Set / Sequence"]
 S --> W["Policy 96 → 32 → 1"]
 H --> W
 W --> Z["Softmax légal"]
```

| Bloc | Dimensions |
|---|---|
| Entité | ID appris 16 + 14 attributs |
| Action | Type 8 + source 32 + cible 32 + acteur 1 + quantité 1 |
| Composition | Somme simultanée / GRU32 ordonné |
| Pile | Tâches bottom-up, GRU16, reset par évaluation |
| Value | Sigmoid : victoire, nul 0.5 |
| Policy | Score par action du moteur |

## Observation

Camp, zone (plateau/main/défausse/proposée), puissance de base/actuelle, octonites, Coriace/Rapide/Furie/Furtif/Chasseur/Poison actifs. Les capacités consommées ou neutralisées sont désactivées selon leur cycle. Identités cachées exclues. Global : PV, Mindbugs, pioches, main adverse, réserve, actif, acteur, tour (11).

| Primitives | Source → cible |
|---|---|
| PLAY | Effet/0 → carte jouée |
| ATTACK | Attaquant → cible/0 |
| BLOCK | Bloqueur → attaquant |
| DESTROY / DISCARD / RECOVER | Effet/0 → carte |
| TOKEN / CONTROL / REVEAL | Effet → carte |
| MINDBUG | 0 → proposée |
| PASS | Contexte/0 → cible/0 |
| RESOLVE | Source → 0 |

Rapide et Furie ne sont pas des types d'actions. Les tâches internes de résolution ont un embedding distinct ; la pile est une continuation, pas l'historique. L'action aléatoire du Figuier encode l'activation, pas le résultat caché.

## Apprentissage

| Élément | Valeur |
|---|---|
| Professeur | IS-G1-S UCT |
| Value | Résultat final, BCE |
| Policy | Visites racine normalisées, cross-entropie |
| Optimisation | AdamW .001, batch 256, 12 epochs max |
| Recherche | PUCT 1.35, 1 monde/itération, aucun monde supplémentaire pour Policy |
| Export | erpv-net.json, parité Dart 1e-4 |

[PyTorch](erpv_net.py) · [Dart](../../lib/ai/erpv_model.dart) · [Encodage](../../lib/ai/erpv_features.dart) · [Recherche](../../lib/ai/erpv_search.dart) · [Protocole](../protocol.json)

État : préparé, non validé. Voir [résultats](../results/README.md).
