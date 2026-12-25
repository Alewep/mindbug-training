import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/cards/creature_card.dart';
import '../../shared/theme/app_theme.dart';

class PlayerBar extends StatelessWidget {
  final String name;
  final int hp, mindbugs, hand, deck, discard;
  const PlayerBar({super.key, required this.name, required this.hp,
    required this.mindbugs, required this.hand, required this.deck, required this.discard});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        Text('Main $hand · Pioche $deck · Défausse $discard',
          style: const TextStyle(color: AppTheme.muted, fontSize: 11)),
      ])),
      const Icon(LucideIcons.heart, size: 19, color: Color(0xFFE68585)),
      const SizedBox(width: 4), Text('$hp', style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(width: 14),
      const Icon(LucideIcons.brain, size: 19, color: Color(0xFFC6A9EC)),
      const SizedBox(width: 4), Text('$mindbugs', style: const TextStyle(fontWeight: FontWeight.w700)),
    ]),
  );
}
class CardStrip extends StatelessWidget {
  final List<CardViewData> cards;
  final CardDensity density;
  final String? selectedId;
  final Set<String> targets;
  final ValueChanged<CardViewData> onSelect, onInspect;
  const CardStrip({super.key, required this.cards, required this.density,
    required this.selectedId, this.targets = const {}, required this.onSelect,
    required this.onInspect});
  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return SizedBox(height: density.height,
      child: const Center(child: Text('Terrain vide', style: TextStyle(color: AppTheme.muted))));
    return SizedBox(height: density.height, child: LayoutBuilder(builder: (context, constraints) {
      final total = cards.length * density.width + (cards.length - 1) * 8;
      return SingleChildScrollView(scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: total < constraints.maxWidth ?
          (constraints.maxWidth - total) / 2 : 0),
        child: Row(children: [
          for (int i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            CreatureCard(key: ValueKey(cards[i].id), card: cards[i], density: density,
              selected: cards[i].id == selectedId, target: targets.contains(cards[i].id),
              onTap: () => onSelect(cards[i]), onLongPress: () => onInspect(cards[i])),
          ],
        ]));
    }));
  }
}
/// Shared rendering surface, independent of demo state and future rules.
class BattleBoard extends StatelessWidget {
  final List<CardViewData> enemy, own, hand;
  final CardDensity density;
  final String? selectedId;
  final Set<String> targets;
  final ValueChanged<CardViewData> onSelect, onInspect;
  final int enemyHp, ownHp, enemyMindbugs, ownMindbugs, enemyHand, enemyDeck, ownDeck, enemyDiscard, ownDiscard;
  final String status;
  const BattleBoard({super.key, required this.enemy, required this.own, required this.hand,
    required this.density, required this.selectedId, required this.onSelect,
    required this.onInspect, this.targets = const {}, this.enemyHp = 2,
    this.ownHp = 3, this.enemyMindbugs = 1, this.ownMindbugs = 1,
    this.enemyHand = 3, this.enemyDeck = 2, this.ownDeck = 1,
    this.enemyDiscard = 3, this.ownDiscard = 4, this.status = 'À TOI DE JOUER'});
  Widget strip(List<CardViewData> cards) => CardStrip(cards: cards, density: density,
    selectedId: selectedId, targets: targets, onSelect: onSelect, onInspect: onInspect);
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(8, 2, 8, 12), children: [
    PlayerBar(name: 'Adversaire', hp: enemyHp, mindbugs: enemyMindbugs,
      hand: enemyHand, deck: enemyDeck, discard: enemyDiscard),
    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (int i = 0; i < enemyHand.clamp(0, 7); i++) Padding(padding: const EdgeInsets.all(2),
        child: Container(width: 22, height: 30, decoration: BoxDecoration(
          color: const Color(0xFF302C35), borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF65576E))),
          child: const Icon(LucideIcons.brain, size: 13, color: Color(0xFFC6A9EC)))),
    ]),
    const SizedBox(height: 4), strip(enemy),
    Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [
      const Expanded(child: Divider()), const SizedBox(width: 8),
      Flexible(child: Text(status, textAlign: TextAlign.center, style: const TextStyle(
        color: AppTheme.accent, fontSize: 11, fontWeight: FontWeight.w700))),
      const SizedBox(width: 8), const Expanded(child: Divider()),
    ])),
    strip(own),
    PlayerBar(name: 'Toi', hp: ownHp, mindbugs: ownMindbugs, hand: hand.length,
      deck: ownDeck, discard: ownDiscard),
    const Divider(height: 12),
    Text('TA MAIN · ${hand.length}', style: const TextStyle(
      fontSize: 11, color: AppTheme.muted, fontWeight: FontWeight.w700)),
    const SizedBox(height: 4), strip(hand),
  ]);
}
