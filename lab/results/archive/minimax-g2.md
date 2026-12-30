# Génération 2 — self-play avec quiescence

## Paramètres

| Élément | Valeur |
|---|---|
| Professeur figé | Petit réseau [582,32,1], commit 6f23b19bc10d287c4c813721fa6d64ddab4eea45 |
| Parties terminées | 100 000 |
| Politique des deux camps | Minimax échantillonné P5 + Q |
| Mondes | 2 |
| Budget par choix | 2 s maximum |
| Exploration | 10 % des choix non forcés |
| Lots | 40 × 2 500 parties |
| Positions | Jusqu'à 16 par partie |
| Cible | Résultat final, perspective aléatoire |
| Architectures candidates | [582,32,1] et [582,128,64,32,1] |

## Pourquoi P5 ?

- Étude précédente : 61,15 % de victoires avec Q à P5, malgré 48 choix sous P5.
- À temps égal de 250 ms, Q ne gagne que 46,95 %.
- Ici, objectif : qualité des données du professeur, pas vitesse sur téléphone.
- Profondeur réelle et retours de secours enregistrés.

## Pipeline

```mermaid
flowchart TD
    A["Smoke test 60 parties"] --> B["40 lots de self-play"]
    B --> C["Validation et fusion 100 000 parties"]
    C --> D["Entraîner deux réseaux depuis zéro"]
    D --> E["1 600 parties contre les anciens réseaux"]
    E --> F["Rapport et poids candidats"]
    F --> G["Décision manuelle d'intégration"]
```

- Professeur identique et figé dans les deux camps ; pas de mise à jour des poids pendant la génération.
- Séparation train/validation/test par partie ; graines de comparaison hors génération.
- Parties interrompues remplacées et comptées.
- Tournoi : 200 paires par architecture et mode (P5 avec/sans Q), mêmes conditions pour ancien et nouveau.
- Poids embarqués et application inchangés tant que les résultats ne sont pas analysés.
- Limites : rotation expérimentale, profondeur non garantie sous budget, mesures serveur.
