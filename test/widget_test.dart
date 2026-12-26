import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mindbug_training/main.dart';
import 'package:mindbug_training/shared/cards/card_view_data.dart';
import 'package:mindbug_training/shared/cards/creature_card.dart';
import 'package:mindbug_training/shared/cards/octonite_counter.dart';
import 'package:mindbug_training/features/battle/adaptive_board.dart';

void main() {
  testWidgets('Accueil et navigation', (tester) async {
    await tester.pumpWidget(const MindbugTrainingApp());
    expect(find.text('Mindbug Training'), findsOneWidget);
    expect(find.text('Composition à confirmer'), findsOneWidget);
    await tester.tap(find.text('Jouer'));
    await tester.pumpAndSettle();
    expect(find.text('Entraînement'), findsOneWidget);
    // pageBack() looks for the English tooltip; the app now uses French localization.
    final back = find.byType(BackButton);
    expect(back, findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Mindbug Training'), findsOneWidget);
  });
  testWidgets('Catalogue et rotations distincts', (tester) async {
    await tester.pumpWidget(const MindbugTrainingApp());
    await tester.tap(find.text('Catalogue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Catalogue global'), findsOneWidget);
    await tester.tap(find.text('Rotations'));
    await tester.pumpAndSettle();
    expect(find.text('Rotations proposées'), findsOneWidget);
  });
  testWidgets('Dimensions fixes et pictogrammes sans décalage', (tester) async {
    const card = CardViewData(id: 'x', name: 'Chou-fleur bionique', basePower: 1,
      keywords: {CardKeyword.frenzy, CardKeyword.tough}, effect: 'Attaque : +8.');
    Future<void> render(CardViewData c, bool selected) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: CreatureCard(card: c, selected: selected)))));
    }
    await render(card, false);
    final size = tester.getSize(find.byType(CreatureCard));
    final sword = tester.getCenter(find.byIcon(LucideIcons.swords));
    final shield = tester.getCenter(find.byIcon(LucideIcons.shield));
    final octonite = tester.getCenter(find.byType(OctoniteCounter));
    await render(card.copyWith(toughSpent: true, octonite: 2, power: 9), true);
    expect(tester.getSize(find.byType(CreatureCard)), size);
    expect(tester.getCenter(find.byIcon(LucideIcons.swords)), sword);
    expect(tester.getCenter(find.byIcon(LucideIcons.shieldOff)), shield);
    expect(tester.getCenter(find.byType(OctoniteCounter)), octonite);
    expect(find.byIcon(LucideIcons.hexagon), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Plateau unique sans défilement, 20 cartes sur écran étroit', (tester) async {
    tester.view.physicalSize=const Size(320,480);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    List<CardViewData> cards(String prefix,int n)=>List.generate(n,(i)=>CardViewData(
      id:'$prefix$i',name:'Créature $i',basePower:7,keywords:{CardKeyword.frenzy,CardKeyword.tough},
      effect:'Attaque : exemple de texte long.'));
    String? selected;
    final board=AdaptiveBattleBoard(enemy:cards('e',9),own:cards('o',6),hand:cards('h',5),
      enemyHp:3,ownHp:2,enemyBugs:1,ownBugs:2,enemyHand:0,enemyDeck:0,ownDeck:0,
      enemyDiscard:0,ownDiscard:0,enemyName:'IA',ownName:'Toi',status:'Tour 1',
      onCard:(c)=>selected=c.id);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(height:380,child:board))));
    expect(find.byType(Scrollable),findsNothing);
    expect(find.byType(CreatureCard),findsNWidgets(20));
    final bounds=tester.getRect(find.byType(AdaptiveBattleBoard));
    Size? reference;
    for(final element in find.byType(CreatureCard).evaluate()){
      final finder=find.byWidget(element.widget);
      final rect=tester.getRect(finder);
      expect(rect.left,greaterThanOrEqualTo(bounds.left-.01));
      expect(rect.right,lessThanOrEqualTo(bounds.right+.01));
      expect(rect.bottom,lessThanOrEqualTo(bounds.bottom+.01));
      reference??=rect.size;
      expect(rect.width,closeTo(reference.width,.01));
      expect(rect.height,closeTo(reference.height,.01));
    }
    await tester.tap(find.byKey(const ValueKey('h4')));
    expect(selected,'h4');
    expect(tester.takeException(),isNull);
  });
}
