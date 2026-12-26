# Design — V0.11.2

## Palette

| Usage | Couleur |
|---|---|
| Fond | `#15191B` |
| Carte | `#222729` |
| Accent | `#B4DB91` |
| Texte | `#E7E9E5` |

## Carte

```text
┌─────────────────────┐
│  7               ⬡2 │
│                     │
│   Ninja Shurigraine │
│     pictogrammes    │
│                     │
│  Texte de l'effet   │
│                     │
└─────────────────────┘
```

- Cartes verticales textuelles, sans illustrations ni zoom.
- Zones fixes ; puissance modifiée en vert/rouge, base en petit.
- Octonite invisible à zéro ; capacités neutralisées grisées/barrées.
- Sélection : bordure sans redimensionnement.
- Appui long : détails complets ; appui simple : sélection.
- Libellés d'accessibilité.

## Pictogrammes Lucide

| Capacité | Icône | Couleur |
|---|---|---|
| Furie | swords | `#E1AE70` |
| Coriace | shield / shield-off | `#91B7E5` |
| Venimeux | skull | `#A8CD83` |
| Furtif | eye-off | `#C6A9EC` |
| Chasseur | crosshair | `#DF9090` |
| Rapide | zap | `#EDD17C` |
| Mindbug | brain | `#C6A9EC` |
| Octonite | hexagon | Quantité au centre |

## Plateau portrait

```text
┌───────────────────────────┐
│ IA · Journal             │
│ Adversaire  PV / Mindbugs │
│ [1][2][3][4][5]  ↔       │
│       Mindbug             │
│ [1][2][3][4][5]  ↔       │
│ Joueur      PV / Mindbugs │
│ [1][2][3][4][5]  ↔ main  │
│    Action contextuelle   │
└───────────────────────────┘
```

| Règle | Comportement |
|---|---|
| Dimensions | 5 emplacements fixes par rangée, taille adaptée à l'écran |
| Défilement | Horizontal indépendant au-delà de 5 cartes |
| Mindbug | Superposition centrale, sans déplacer le plateau |
| Combat | Collision, recul, fondu des destructions |
| Audio | Sons synthétiques synchronisés, désactivables |
| Actions | Sélection directe puis confirmation, sans doublons |
| Informations | Compteurs compacts, journal et détails dédiés |

## Revue

| Symbole | Classe | Couleur |
|---|---|---|
| !! | Brillant | `#73D4D0` |
| ★ | Meilleur | `#B4DB91` |
| ✓ | Bon coup | `#96BA95` |
| ? | Erreur | `#EFB95E` |
| ?? | Gaffe | `#E68585` |

- Résumé des classes, puis plateau original décision par décision.
- Comparaison joué/meilleur ; surbrillance et alternatives.
- Navigation première, précédente, suivante, dernière.
