import 'package:flutter/material.dart';
import '../../shared/widgets/section_panel.dart';
class CatalogPage extends StatelessWidget {
  const CatalogPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16),children: const [
    SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      Text('Catalogue global',style: TextStyle(fontSize: 20,fontWeight: FontWeight.w600)),
      SizedBox(height: 12),
      Text('Toutes les cartes connues, indépendamment des rotations et extensions.'),
      SizedBox(height: 8),
      Text('Catalogue non renseigné. Import prévu en V0.3.'),
    ])),
  ]);
}
