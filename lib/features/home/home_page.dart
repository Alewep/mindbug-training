import 'package:flutter/material.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/section_panel.dart';
class HomePage extends StatelessWidget {
  const HomePage({super.key});
  static const modules = <(String,String,String)>[
    ('Jouer','Affronter le moteur IA','V0.8'),
    ('Puzzles','Résoudre des positions tactiques','V0.12'),
    ('Analyser','Étudier les coups et les variantes','V0.11'),
    ('Éditeur','Construire une position','V0.14'),
  ];
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('ENTRAÎNEMENT STRATÉGIQUE',style: TextStyle(color: AppTheme.accent,letterSpacing: 1.4)),
      const SizedBox(height: 12),
      const SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
        Text('ROTATION ONLINE',style: TextStyle(color: AppTheme.muted)),
        SizedBox(height: 6),
        Text('Composition à confirmer',style: TextStyle(fontWeight: FontWeight.w600,fontSize: 18)),
        Text('Aucune rotation jouable dans cette version.'),
      ])),
      const SizedBox(height: 20),
      for (final (title,subtitle,version) in modules) ...[
        Card(color: AppTheme.surface,child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          title: Text(title,style: const TextStyle(fontSize: 20,fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),trailing: const Icon(Icons.chevron_right,color: AppTheme.accent),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(appBar: AppBar(title: Text(title)),
              body: SafeArea(child: ListView(padding: const EdgeInsets.all(16),children: [
                SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                  Text(subtitle),const SizedBox(height: 12),
                  Text('Prévu en $version',style: const TextStyle(color: AppTheme.accent)),
                  const Text('Cet écran valide uniquement la navigation de la V0.1. Fonctionnalité non implémentée.'),
                ])),
              ]))),
          )),
        )),
        const SizedBox(height: 8),
      ],
      const Text('Prototype non officiel · V0.1.0 · Hors ligne',style: TextStyle(color: AppTheme.muted)),
    ],
  );
}
