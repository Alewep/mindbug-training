# Roadmap

## Livré

| Version | Fonction |
|---|---|
| 0.1–0.2 | Socle Flutter, cartes et plateau |
| 0.3–0.4 | Catalogue, rotations, import/export |
| 0.5–0.7 | Combat, Mindbugs, effets et octonite |
| 0.8–0.9 | Minimax, transpositions, isolate |
| 0.10–0.10.3 | Information cachée, interface, mises à jour |
| 0.10.4–0.10.6 | Catalogue V4, FR/EN, plateau fixe, 32 mécaniques |
| 0.10.7 | Deux réseaux entraînés sur 100 000 parties |
| 0.10.8–0.10.9 | Optimisation moteur/IA, interface compacte |
| 0.11.0–0.11.1 | Mode analyse et revue guidée |
| 0.11.2 | Quiescence expérimentale |
| 0.11.3 | Nomenclature MLP, génération 2, quiescence configurable |
| **0.11.4** | Presets d’entraînement, temps optionnel, reset et Elo |

## Priorités actuelles

- [x] Étude contrôlée de la quiescence : 4 000 parties (EXP-003).
- [x] Mesurer la quiescence et ISMCTS sans rollout à temps égal (EXP-003, EXP-006).
- [ ] Décider du maintien de la quiescence.
- [ ] Vérifier les interactions de règles sur Mindbug Online.
- [ ] Valider les mises à jour signées sur téléphone.
- [x] Minimax G2 et ISMCTS G1 entraînés indépendamment.
- [ ] Valider le tournoi croisé G1 (EXP-008) avant de définir ISMCTS G2.
- [ ] Sélectionner la prochaine génération Minimax à partir de protocoles comparables.

Suivi scientifique indépendant de la version applicative : [laboratoire](research/README.md) et [résultats](research/RESULTS.md).

## Suite

| Version prévue | Livrable | Validation |
|---|---|---|
| 0.12 | Puzzles tactiques | Résoudre et réfuter |
| 0.13 | Génération automatique | Qualité et solution vérifiée |
| 0.14 | Éditeur de positions | Reproduire une partie |
| 1.0 | Statistiques, progression, sauvegardes | Usage quotidien |

Une APK par version ; validation sur téléphone avant la suivante. Calendrier non fixé.
