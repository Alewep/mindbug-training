import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/data/app_language.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/search.dart';
import 'package:mindbug_training/features/battle/adaptive_board.dart';
import 'package:mindbug_training/features/battle/battle_selection.dart';
import 'package:mindbug_training/features/battle/game_page.dart';
import 'package:mindbug_training/shared/cards/card_view_data.dart';
import 'package:mindbug_training/shared/cards/creature_card.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  setUpAll(()async{
    data=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),
      [await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
  });
  setUp(()=>AppLanguage.current='fr');
  Unit u(String id,String def)=>Unit(id,data.cards[def]!);
  test('Selection exposes no per-card duplicates, only explicitly selected legal moves',(){
    final legal=[const Move('play','a'),const Move('play','b'),
      const Move('attack','c'),const Move('action','c','x'),const Move('action','c','y')];
    final selection=BattleSelection();
    expect(selection.confirmations(legal),isEmpty);
    selection.select('a',legal);
    expect(selection.confirmations(legal),[const Move('play','a')]);
    selection.select('c',legal);
    expect(selection.confirmations(legal),[const Move('attack','c')]);
    expect(selection.targets(legal),{'c','x','y'});
    selection.select('y',legal);
    expect(selection.confirmations(legal),[const Move('action','c','y')]);
    selection.clear();
    expect(selection.confirmations([const Move('pass'),const Move('block','b')]),[const Move('pass')]);
  });
  test('Two-card effects and one-sided sacrifice remain selectable',(){
    final selection=BattleSelection();
    final legal=[const Move('discard_pair','a','b'),const Move('discard_pair','a','c'),const Move('skip')];
    selection.select('b',legal);selection.select('a',legal);
    expect(selection.confirmations(legal),[const Move('discard_pair','a','b'),const Move('skip')]);
    selection.clear();
    selection.select('x',[const Move('sacrifice','','x')]);
    expect(selection.confirmations([const Move('sacrifice','','x')]),[const Move('sacrifice','','x')]);
  });
  test('Combat event carries both creature IDs before destruction and retains original rules',(){
    final g=Game.position(data.cards,[Side()..board.add(u('a','space_whale')),
      Side()..board.add(u('b','octopus'))]).after(const Move('attack','a'));
    final events=<BattleEvent>[];
    final result=g.after(const Move('block','b'),onEvent:(e,state){
      events.add(e);
      if(e.kind=='combat'){
        expect(state.board('a'),isNotNull);expect(state.board('b'),isNotNull);
      }
    });
    final clash=events.singleWhere((e)=>e.kind=='combat');
    expect(clash.card?.id,'a');expect(clash.targetId,'b');
    expect(events.indexWhere((e)=>e.kind=='destroy'),greaterThan(events.indexOf(clash)));
    expect(result.board('b'),isNull);expect(result.board('a'),isNotNull);
  });
  testWidgets('Only a selected hand card gets a Play confirmation',(tester)async{
    final g=Game.position(data.cards,[Side()..hand.addAll([u('a','apple_bot'),u('b','seed_ninja')]),
      Side()..board.add(u('c','octopus'))]);
    await tester.pumpWidget(MaterialApp(home:GamePage(game:g,mode:AiMode.local,depth:3)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-play')),findsNothing);
    await tester.tap(find.byKey(const ValueKey('a')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-play')),findsOneWidget);
    expect(tester.widget<CreatureCard>(find.byKey(const ValueKey('a'))).selected,isTrue);
    await tester.tap(find.byKey(const ValueKey('b')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-play')),findsOneWidget);
    expect(tester.widget<CreatureCard>(find.byKey(const ValueKey('b'))).selected,isTrue);
  });
  testWidgets('Pending Mindbug stays in the center with two confirmations',(tester)async{
    final g=Game.position(data.cards,[Side()..hand.add(u('a','apple_bot'))..board.add(u('x','seed_ninja')),
      Side()..board.add(u('y','octopus'))]).after(const Move('play','a'));
    await tester.pumpWidget(MaterialApp(home:GamePage(game:g,mode:AiMode.local,depth:3)));
    await tester.pumpAndSettle();
    final pending=find.byKey(const ValueKey('a'));
    expect(pending,findsOneWidget);
    final board=tester.widget<AdaptiveBattleBoard>(find.byType(AdaptiveBattleBoard));
    expect(board.pending?.id,'a');
    final middle=tester.getCenter(pending).dy;
    expect(middle,greaterThan(tester.getRect(find.byKey(const ValueKey('x'))).bottom));
    expect(middle,lessThan(tester.getRect(find.byKey(const ValueKey('y'))).top));
    expect(find.byKey(const ValueKey('confirm-accept')),findsOneWidget);
    expect(find.byKey(const ValueKey('confirm-mindbug')),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Block: only selected defender gets one generic button',(tester)async{
    final g=Game.position(data.cards,[Side()..board.add(u('a','space_whale')),
      Side()..board.addAll([u('b','octopus'),u('c','seed_ninja')])]).after(const Move('attack','a'));
    await tester.pumpWidget(MaterialApp(home:GamePage(game:g,mode:AiMode.local,depth:3)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-block')),findsNothing);
    expect(find.byKey(const ValueKey('confirm-pass')),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('c')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('confirm-block')),findsOneWidget);
    expect(find.text('Bloquer'),findsOneWidget);
    expect(tester.widget<CreatureCard>(find.byKey(const ValueKey('c'))).selected,isTrue);
  });
  testWidgets('Collision cards meet edge-to-edge and then recoil',(tester)async{
    const a=CardViewData(id:'a',name:'Attacker',basePower:7);
    const b=CardViewData(id:'b',name:'Defender',basePower:4);
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Center(child:SizedBox(width:340,height:440,
      child:AdaptiveBattleBoard(enemy:[b],own:[a],hand:[],enemyHp:3,ownHp:3,enemyBugs:2,ownBugs:2,
        enemyHand:0,enemyDeck:0,ownDeck:0,enemyDiscard:0,ownDiscard:0,enemyName:'B',ownName:'A',status:'Combat',
        animatedId:'a',collisionTargetId:'b',animationKind:'combat',animationSerial:1)))))));
    await tester.pump();
    final source=find.byKey(const ValueKey('impact-source')),target=find.byKey(const ValueKey('impact-target'));
    expect(source,findsOneWidget);expect(target,findsOneWidget);
    final before=tester.getRect(source);
    await tester.pump(const Duration(milliseconds:224));
    final hitA=tester.getRect(source),hitB=tester.getRect(target);
    expect(hitA.top,closeTo(hitB.bottom,2));
    expect(hitA.center.dx,closeTo(hitB.center.dx,2));
    await tester.pump(const Duration(milliseconds:336));
    expect(tester.getRect(source).center.dy,closeTo(before.center.dy,1));
    expect(tester.takeException(),isNull);
  });
}
