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
  testWidgets('Five fixed slots, independent horizontal scrolling and stable rows', (tester) async {
    tester.view.physicalSize=const Size(320,480);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    List<CardViewData> cards(String prefix,int n)=>List.generate(n,(i)=>CardViewData(
      id:'$prefix$i',name:'Creature $i',basePower:7,keywords:{CardKeyword.frenzy,CardKeyword.tough},
      effect:'Attack: example.'));
    String? selected;
    Future<void> render(int e,int o,int h,{CardViewData? pending})async{
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:SizedBox(height:380,child:AdaptiveBattleBoard(
        enemy:cards('e',e),own:cards('o',o),hand:cards('h',h),pending:pending,
        enemyHp:3,ownHp:2,enemyBugs:1,ownBugs:2,enemyHand:0,enemyDeck:0,ownDeck:0,
        enemyDiscard:0,ownDiscard:0,enemyName:'IA',ownName:'Toi',status:'Tour 1',
        onCard:(c)=>selected=c.id)))));
      await tester.pumpAndSettle();
    }
    Finder zone(String name)=>find.byKey(ValueKey('zone-$name'));
    Finder card(String id)=>find.byKey(ValueKey(id));
    Finder scroll(String name)=>find.byKey(ValueKey('scroll-$name'));
    await render(5,5,5);
    expect(find.byType(Scrollable),findsNothing);
    final rects={for(final n in ['enemy','own','hand'])n:tester.getRect(zone(n))};
    final size=tester.getSize(card('h0'));
    final first= tester.getRect(card('o0'));
    for(final n in ['enemy','own','hand']){
      expect(rects[n]!.width,closeTo(size.width*5+4*BoardFit.gap,.01));
    }
    await render(9,6,8);
    expect(find.byType(Scrollable),findsNWidgets(3));
    for(final n in rects.keys){expect(tester.getRect(zone(n)),rects[n]);}
    expect(tester.getRect(card('o0')),first);
    expect(tester.getSize(card('h0')),size);
    expect(tester.getRect(card('e4')).right,closeTo(rects['enemy']!.right,.01));
    expect(tester.getRect(card('e5')).left,greaterThan(rects['enemy']!.right));
    final ownBefore=tester.getRect(card('o0'));
    await tester.drag(scroll('enemy'),const Offset(-500,0));
    await tester.pumpAndSettle();
    expect(tester.getRect(card('e8')).right,closeTo(rects['enemy']!.right,1));
    expect(tester.getRect(card('o0')),ownBefore);
    await tester.drag(scroll('hand'),const Offset(-500,0));
    await tester.pumpAndSettle();
    await tester.tap(card('h7'));
    expect(selected,'h7');
    final lastHand=tester.getRect(card('h7'));
    final lastEnemy=tester.getRect(card('e8'));
    await render(9,6,8,pending:const CardViewData(id:'pending',name:'Mindbug card',basePower:7));
    expect(find.byKey(const ValueKey('mindbug-overlay')),findsOneWidget);
    for(final n in rects.keys){expect(tester.getRect(zone(n)),rects[n]);}
    expect(tester.getRect(card('h7')),lastHand);
    expect(tester.getRect(card('e8')),lastEnemy);
    await render(9,6,8);
    expect(find.byKey(const ValueKey('mindbug-overlay')),findsNothing);
    expect(tester.getRect(card('h7')),lastHand);
    expect(tester.getRect(card('e8')),lastEnemy);
    await render(0,1,2);
    expect(find.byType(Scrollable),findsNothing);
    for(final n in rects.keys){expect(tester.getRect(zone(n)),rects[n]);}
    expect(tester.getSize(card('h0')),size);
    expect(tester.takeException(),isNull);
  });
}
