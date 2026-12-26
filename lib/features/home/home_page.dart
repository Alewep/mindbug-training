import '../../data/app_language.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/theme/app_theme.dart';
import '../../data/data_store.dart';
import '../../shared/widgets/section_panel.dart';
import '../battle/training_menu.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});
  List<(String,String,String,IconData)> get modules => <(String,String,String,IconData)>[
    (tr('Jouer','Play'),tr('Parties locales et contre l’IA','Local games and games against AI'),'V0.8',LucideIcons.swords),
    ('Puzzles',tr('Résoudre des positions tactiques','Solve tactical positions'),'V0.12',LucideIcons.puzzle),
    (tr('Analyser','Analyze'),tr('Étudier les coups et les variantes','Study moves and variations'),'V0.11',LucideIcons.chartLine),
    (tr('Éditeur','Editor'),tr('Construire une position','Build a position'),'V0.14',LucideIcons.layoutGrid),
  ];
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text(tr('ENTRAÎNEMENT STRATÉGIQUE','STRATEGIC TRAINING'),style:const TextStyle(color: AppTheme.accent,letterSpacing: 1.4)),
      const SizedBox(height: 12),
      ListenableBuilder(listenable: DataStore.instance, builder: (context, _) {
        final r = DataStore.instance.selected;
        return SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
          Text(tr('ROTATION ACTIVE','ACTIVE ROTATION'),style:const TextStyle(color: AppTheme.muted)),
          const SizedBox(height: 6),
          Text(r?.name ?? tr('Composition à confirmer','Unconfirmed composition'),style: const TextStyle(fontWeight: FontWeight.w600,fontSize: 18)),
          Text(r == null ? tr('Aucune rotation sélectionnée.','No rotation selected.') : tr('${r.copies.length} cartes · ${r.total} exemplaires · ${r.complete ? "complète" : "à confirmer"}','${r.copies.length} cards · ${r.total} copies · ${r.complete ? "complete" : "unconfirmed"}')),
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
            builder: (_) => title == tr('Jouer','Play') ? const TrainingMenu() :
              Scaffold(appBar: AppBar(title: Text(title)),
              body: SafeArea(child: ListView(padding: const EdgeInsets.all(16),children: [
                SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                  Text(subtitle),const SizedBox(height: 12),
                  Text(tr('Prévu en $version','Planned for $version'),style: const TextStyle(color: AppTheme.accent)),
                  Text(tr('Fonctionnalité non implémentée.','Feature not implemented.')),
                ])),
              ]))),
          )),
        )),
        const SizedBox(height: 8),
      ],
      Text(tr('Prototype non officiel · V0.10.5 · Hors ligne','Unofficial prototype · V0.10.5 · Offline'),style:const TextStyle(color: AppTheme.muted)),
    ],
  );
}
