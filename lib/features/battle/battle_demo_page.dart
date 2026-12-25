import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/cards/creature_card.dart';
import '../../shared/cards/keyword_icon.dart';
import '../../shared/theme/app_theme.dart';
import 'battle_board.dart';

class BattleDemoPage extends StatefulWidget {
  const BattleDemoPage({super.key});
  @override
  State<BattleDemoPage> createState() => _BattleDemoPageState();
}
class _BattleDemoPageState extends State<BattleDemoPage> {
  CardDensity density = CardDensity.normal;
  late List<CardViewData> enemy, own, hand;
  String? selectedId;
  bool targeting = false;
  String message = 'Sélectionne une carte ou maintiens pour l’agrandir.';
  static const initialEnemy = [
    CardViewData(id: 'e1', name: 'Vannihile', basePower: 9, keywords: {CardKeyword.tough}),
    CardViewData(id: 'e2', name: 'Psycho romanesco', basePower: 5,
      keywords: {CardKeyword.poisonous}, effect: 'Jouer : prise de contrôle.'),
  ];
  static const initialOwn = [
    CardViewData(id: 'o1', name: 'Chou-fleur bionique', basePower: 1,
      keywords: {CardKeyword.frenzy, CardKeyword.tough}, toughSpent: true,
      effect: 'Attaque : +8 de puissance pendant le tour.'),
    CardViewData(id: 'o2', name: 'Oignons-Cyborg', basePower: 4, octonite: 2,
      effect: 'Action : détruisez un ennemi. Effectuez un autre tour.'),
    CardViewData(id: 'o3', name: 'Poireaux mutants', basePower: 5,
      keywords: {CardKeyword.frenzy}, effect: 'Attaque : détruisez les ennemis Furtifs et/ou Venimeux.'),
  ];
  static const initialHand = [
    CardViewData(id: 'h1', name: 'Haricoïde', basePower: 5, keywords: {CardKeyword.poisonous},
      effect: 'Jouer : si vous avez moins de PV, volez 1 PV.'),
    CardViewData(id: 'h2', name: 'Chlorogriffe', basePower: 8, keywords: {CardKeyword.frenzy},
      effect: 'Jouer : détruisez une créature alliée et une ennemie.'),
    CardViewData(id: 'h3', name: "Pom' Bot", basePower: 3, keywords: {CardKeyword.sneaky},
      effect: 'Détruit : gagnez 2 PV.'),
    CardViewData(id: 'h4', name: 'Rhubarbare', basePower: 10, keywords: {CardKeyword.swift},
      effect: 'Détruit : défaussez une carte.'),
    CardViewData(id: 'h5', name: 'Commando Quetsche', basePower: 2,
      keywords: {CardKeyword.frenzy, CardKeyword.hunter},
      effect: 'Attaque : dépensez un jeton pour gagner de la puissance.'),
  ];
  @override
  void initState() { super.initState(); reset(); }
  void reset() {
    enemy = [...initialEnemy]; own = [...initialOwn]; hand = [...initialHand];
    selectedId = null; targeting = false;
    message = 'Sélectionne une carte ou maintiens pour l’agrandir.';
  }
  CardViewData? get selected {
    for (final c in [...enemy, ...own, ...hand]) { if (c.id == selectedId) return c; }
    return null;
  }
  bool get inHand => hand.any((c) => c.id == selectedId);
  bool get isOwn => own.any((c) => c.id == selectedId);
  void select(CardViewData c) => setState(() {
    if (targeting && enemy.any((e) => e.id == c.id)) {
      targeting = false;
      message = 'Cible sélectionnée : ${c.name}. Aucun combat réel.';
    } else {
      selectedId = c.id; targeting = false; message = c.name;
    }
  });
  void replace(CardViewData card) {
    enemy = [for (final c in enemy) c.id == card.id ? card : c];
    own = [for (final c in own) c.id == card.id ? card : c];
    hand = [for (final c in hand) c.id == card.id ? card : c];
  }
  Future<void> inspect(CardViewData card) async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true,
      builder: (context) => SafeArea(child: SingleChildScrollView(
        padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
          CreatureCard(card: card, density: CardDensity.comfort),
          const SizedBox(height: 12), Text(card.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(card.effect.isEmpty ? 'Aucun effet textuel dans cette démo.' : card.effect, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          for (final k in CardKeyword.values)
            if (card.keywords.contains(k)) Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              KeywordIcon(keyword: k, spent: k == CardKeyword.tough && card.toughSpent,
                suppressed: card.suppressed.contains(k)),
              const SizedBox(width: 8), Text(KeywordIcon.label(k)),
            ]),
          const SizedBox(height: 16),
          const Text('Données de démonstration, non validées.', style: TextStyle(color: AppTheme.muted)),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
        ]),
      )),
    );
  }
  Future<void> editStates() async {
    final c = selected;
    if (c == null) return;
    var draft = c;
    final result = await showModalBottomSheet<CardViewData>(context: context,
      isScrollControlled: true, builder: (context) => StatefulBuilder(builder: (context, localSet) =>
        SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(
          mainAxisSize: MainAxisSize.min, children: [
          CreatureCard(card: draft, density: CardDensity.comfort),
          const SizedBox(height: 8),
          Row(children: [
            const Expanded(child: Text('Puissance')),
            IconButton(onPressed: draft.power > 0 ? () => localSet(() => draft = draft.copyWith(power: draft.power - 1)) : null,
              icon: const Icon(LucideIcons.minus)),
            Text('${draft.power}'),
            IconButton(onPressed: draft.power < 99 ? () => localSet(() => draft = draft.copyWith(power: draft.power + 1)) : null,
              icon: const Icon(LucideIcons.plus)),
          ]),
          Row(children: [
            const Expanded(child: Text('Octonites')),
            IconButton(onPressed: draft.octonite > 0 ? () => localSet(() => draft = draft.copyWith(octonite: draft.octonite - 1)) : null,
              icon: const Icon(LucideIcons.minus)),
            Text('${draft.octonite}'),
            IconButton(onPressed: draft.octonite < 99 ? () => localSet(() => draft = draft.copyWith(octonite: draft.octonite + 1)) : null,
              icon: const Icon(LucideIcons.plus)),
          ]),
          if (draft.keywords.contains(CardKeyword.tough)) SwitchListTile(
            title: const Text('Coriace consommé'), value: draft.toughSpent,
            onChanged: (v) => localSet(() => draft = draft.copyWith(toughSpent: v))),
          for (final k in CardKeyword.values)
            if (draft.keywords.contains(k)) SwitchListTile(
              title: Text('Neutraliser ${KeywordIcon.label(k)}'),
              value: draft.suppressed.contains(k),
              onChanged: (v) => localSet(() {
                final next = {...draft.suppressed};
                if (v) { next.add(k); } else { next.remove(k); }
                draft = draft.copyWith(suppressed: next);
              })),
          FilledButton(onPressed: () => Navigator.pop(context, draft), child: const Text('Appliquer')),
        ])))),
    );
    if (!mounted || result == null) return;
    setState(() { replace(result); message = 'États visuels modifiés.'; });
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Démo du plateau'),
      actions: [IconButton(tooltip: 'Réinitialiser', icon: const Icon(LucideIcons.rotateCcw),
        onPressed: () => setState(reset))]),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: SegmentedButton<CardDensity>(
        segments: [for (final d in CardDensity.values) ButtonSegment(value: d, label: Text(d.label))],
        selected: {density}, onSelectionChanged: (s) => setState(() => density = s.first),
        showSelectedIcon: false,
      )),
      const Padding(padding: EdgeInsets.symmetric(vertical: 4),
        child: Text('DÉMONSTRATION VISUELLE · PAS DE RÈGLES', style: TextStyle(fontSize: 10, color: AppTheme.muted))),
      Expanded(child: BattleBoard(enemy: enemy, own: own, hand: hand,
        density: density, selectedId: selectedId,
        targets: targeting ? enemy.map((c) => c.id).toSet() : const {},
        status: targeting ? 'CHOISIR UNE CIBLE (DÉMO)' : 'À TOI DE JOUER (DÉMO)',
        onSelect: select, onInspect: inspect)),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.fromLTRB(8, 5, 8, 8), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(message, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
        Row(children: [
          IconButton(tooltip: 'Inspecter', onPressed: selected == null ? null : () => inspect(selected!),
            icon: const Icon(LucideIcons.info)),
          IconButton(tooltip: 'Modifier les états', onPressed: selected == null ? null : editStates,
            icon: const Icon(LucideIcons.slidersHorizontal)),
          const SizedBox(width: 4),
          Expanded(child: FilledButton(
            onPressed: inHand ? () => setState(() {
              final c = selected!; hand.removeWhere((x) => x.id == c.id); own.add(c);
              message = 'Carte déplacée sur le terrain (démo).';
            }) : isOwn ? () => setState(() {
              targeting = !targeting; message = targeting ? 'Choisis une cible adverse.' : 'Ciblage annulé.';
            }) : null,
            child: Text(inHand ? 'Jouer (démo)' : targeting ? 'Annuler' : 'Attaquer (démo)'),
          )),
        ]),
      ])),
    ])),
  );
}
