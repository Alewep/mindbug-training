import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/theme/app_theme.dart';
import '../../data/data_store.dart';
import '../../shared/widgets/section_panel.dart';
import '../battle/training_menu.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  static const modules = <(String,String,String,IconData)>[
    ('Jouer','Parties locales et contre l’IA','V0.8',LucideIcons.swords),
    ('Puzzles','Résoudre des positions tactiques','V0.12',LucideIcons.puzzle),
    ('Analyser','Étudier les coups et les variantes','V0.11',LucideIcons.chartLine),
    ('Éditeur','Construire une position','V0.14',LucideIcons.layoutGrid),
  ];
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('ENTRAÎNEMENT STRATÉGIQUE',style: TextStyle(color: AppTheme.accent,letterSpacing: 1.4)),
      const SizedBox(height: 12),
      ListenableBuilder(listenable: DataStore.instance, builder: (context, _) {
        final r = DataStore.instance.selected;
        return SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
          const Text('ROTATION ACTIVE',style: TextStyle(color: AppTheme.muted)),
          const SizedBox(height: 6),
          Text(r?.name ?? 'Composition à confirmer',style: const TextStyle(fontWeight: FontWeight.w600,fontSize: 18)),
          Text(r == null ? 'Aucune rotation sélectionnée.' : '${r.copies.length} cartes · ${r.total} exemplaires · ${r.complete ? "complète" : "à confirmer"}'),
        ]));
      }),
      const SizedBox(height: 20),
      for (final (title,subtitle,version,glyph) in modules) ...[
        Card(color: AppTheme.surface,child: ListTile(
          contentPadding: const EdgeInsets.all(12),
          leading: Icon(glyph,color: AppTheme.accent),
          title: Text(title,style: const TextStyle(fontSize: 20,fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),trailing: const Icon(Icons.chevron_right,color: AppTheme.accent),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => title == 'Jouer' ? const TrainingMenu() :
              Scaffold(appBar: AppBar(title: Text(title)),
              body: SafeArea(child: ListView(padding: const EdgeInsets.all(16),children: [
                SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                  Text(subtitle),const SizedBox(height: 12),
                  Text('Prévu en $version',style: const TextStyle(color: AppTheme.accent)),
                  const Text('Fonctionnalité non implémentée.'),
                ])),
              ]))),
          )),
        )),
        const SizedBox(height: 8),
      ],
      const Text('Prototype non officiel · V0.10.2 · Hors ligne',style: TextStyle(color: AppTheme.muted)),
    ],
  );
}
