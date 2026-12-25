import 'package:flutter/material.dart';
import '../../shared/widgets/section_panel.dart';
class RotationsPage extends StatelessWidget {
  const RotationsPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16),children: const [
    SectionPanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      Text('Rotations proposées',style: TextStyle(fontSize: 20,fontWeight: FontWeight.w600)),
      SizedBox(height: 12),
      Text('Une rotation référence des cartes du catalogue et leurs quantités, toutes extensions confondues.'),
      SizedBox(height: 8),
      Text('Aucune rotation validée. Gestionnaire prévu en V0.4.'),
    ])),
  ]);
}
