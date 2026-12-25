# Architecture
Flutter Android, moteur Dart pur, sans serveur requis.
## Données
Catalogue global : identifiants stables, révisions, extension, puissance, mots-clés, texte, effets déclaratifs, statut de validation. Rotations : identifiant, révision, type, références de cartes et quantités, toutes extensions confondues. Alias online_current vers une version immuable. Ne jamais supposer la composition officielle. Manifest versionné, empreintes SHA-256, compatibilité moteur, téléchargement et validation avant remplacement atomique, dernière version valide hors ligne. Une carte connue peut ne pas être jouable ; refuser les effets non implémentés. Parties/puzzles figent les versions de données et de règles.
## Moteur
GameState immuable, LegalActions, ApplyAction, décisions explicites (joueur actif différent du décideur pour Mindbug/blocage), événements déterministes et aléatoire reproductible. Séparer carte et instance, contrôleur/propriétaire, états, octonite. Effets génériques et exceptions testées. Aucune rotation en dur.
## IA
Minimax alpha-bêta à information complète, acteur réel de chaque décision, tables de transposition, recherche bornée et isolate. ISMCTS sur observations autorisées uniquement. Un score heuristique ne constitue pas une preuve de victoire ni une probabilité. Solveur vérifie toutes les réponses avant de déclarer une victoire forcée.
## Interface
Composants réutilisables CreatureCard, KeywordIcon, OctoniteCounter, BattleBoard, HandPanel, PlayerBar, ActionBar, DecisionSheet.
## Livraison
Tests, analyse statique, APK de test via GitHub Actions. Clé de test persistante dans un secret, jamais dans Git. V0.1 sans moteur ni catalogue validé.
