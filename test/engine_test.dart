import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/shared/cards/card_view_data.dart';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  setUpAll(()async{data=GameData.parse(await rootBundle.loadString('data/snapshots/v3.json'));});
  Unit u(String id,String def)=>Unit(id,data.cards[def]!);
  test('Mindbug: décision adverse, vol, nouvelle action du joueur actif',(){
    final a=Side()..hand.addAll([u('a','vannihile'),u('b','chou')]);
    final b=Side();
    final g=Game.position(data.cards,[a,b]);
    g.apply(const Move('play','a'));expect(g.actor,1);
    g.apply(const Move('mindbug'));expect(g.sides[1].bugs,1);
    expect(g.sides[1].board.single.uid,'a');expect(g.actor,0);expect(g.turn,1);
  });
  test('Furie et victoire directe',(){
    final a=Side()..board.add(u('a','poireaux'));
    final b=Side()..hp=2;
    final g=Game.position(data.cards,[a,b]);
    g.apply(const Move('attack','a'));g.apply(const Move('pass'));
    g.apply(const Move('attack','a'));g.apply(const Move('pass'));
    expect(g.winner,0);
  });
  test('Coriace absorbe une seule destruction par Venimeux',(){
    final a=Side()..board.add(u('a','haricoide'));
    final b=Side()..board.add(u('b','vannihile'));
    final g=Game.position(data.cards,[a,b]);
    g.apply(const Move('attack','a'));g.apply(const Move('block','b'));
    expect(g.sides[1].board.single.spent,isTrue);
    expect(g.sides[0].board,isEmpty);
  });
  test('Oignons : distribution puis action tour supplémentaire',(){
    final a=Side()..hand.add(u('a','oignons'));
    final b=Side()..bugs=0..board.add(u('b','vannihile'));
    final g=Game.position(data.cards,[a,b]);
    g.apply(const Move('play','a'));g.apply(const Move('token','a'));
    expect(g.sides[0].board.single.tokens,1);
    // Opponent takes a normal turn.
    g.apply(const Move('attack','b'));g.apply(const Move('pass'));
    g.apply(const Move('action','a','b'));
    expect(g.actor,0);expect(g.sides[1].board.single.spent,isTrue);
    expect(g.sides[0].board.single.tokens,0);
  });
  test('Événements ordonnés et recherche inchangée',(){
    final a=Side()..board.add(u('a','haricoide'));
    final b=Side()..board.add(u('b','vannihile'));
    final g=Game.position(data.cards,[a,b]).after(const Move('attack','a'));
    final events=<BattleEvent>[];
    final snapshots=<Game>[];
    final m=const Move('block','b');
    final result=g.after(m,onEvent:(event,state){events.add(event);snapshots.add(state.clone());});
    expect(result.key,g.after(m).key);
    expect(events.map((e)=>e.kind),containsAllInOrder(['block','combat','destroy','shield','turn']));
    expect(snapshots.first.sides[0].board.single.uid,'a');
    expect(snapshots.last.sides[1].board.single.spent,isTrue);
    expect(g.sides[1].board.single.spent,isFalse);
  });
  test('Rotation incomplète rejetée ; entraînement filtré disponible',(){
    final r=data.rotations.values.first;
    expect(()=>Game.start(data,r),throwsStateError);
    final g=Game.start(data,r,trainingSubset:true,seed:1);
    expect(g.sides.every((s)=>s.hand.length==5&&s.deck.length==5),isTrue);
    expect(g.pool.values.fold(0,(a,b)=>a+b),46);
  });

  test('Catalogue révision 3 : noms confirmés, quantités inchangées',(){
    final expected={
      'topinambour':'Topinambourrin',
      'ninja':'Ninja Shurigraine',
      'sentinelle':'Sentinelle de la Grappetrice',
      'klepto':'Végétaux Kleptos',
      'baleine':'Baleinoptèrgine sidérale',
      'sardine':'Le huitième jardinier',
    };
    expect(data.revision,3);
    for(final e in expected.entries){expect(data.cards[e.key]!.name,e.value);}
    expect(data.cards['sardine']!.effect,startsWith('Attaque :'));
    expect(data.cards['sardine']!.octonite,1);
    expect(data.cards['sardine']!.mechanic,'garden_discard');
    expect(data.cards.values.every(Game.supports),isTrue);
    final r=data.rotations['online_capture']!;
    expect(r.copies.length,32);
    expect(r.total,46);
    expect(r.complete,isFalse);
  });
  group('Ninja Shurigraine contre Octopulpe',(){
    for(final initial in [0,1,2]){
      test('$initial octonite : coût avant calcul des bloqueurs',(){
        final a=Side()..board.add(Unit('ninja',data.cards['ninja']!,tokens:initial));
        final b=Side()..board.addAll([u('octo','octopulpe'),u('furtif','pom_bot')]);
        final g=Game.position(data.cards,[a,b]);
        expect(g.suppressed(g.board('ninja')!,0),initial>0);
        g.apply(const Move('attack','ninja'));
        final ninja=g.board('ninja')!;
        expect(ninja.tokens,initial==0?0:initial-1);
        expect(ninja.tempSneaky,initial>0);
        expect(g.has(ninja,0,CardKeyword.sneaky),initial==1);
        expect(g.phase,'block');
        expect(g.actor,1);
        expect(g.legal(),unorderedEquals([
          const Move('pass'),
          if(initial!=1)const Move('block','octo'),
          const Move('block','furtif'),
        ]));
        g.apply(const Move('pass'));
        expect(g.sides[1].hp,2);
        expect(g.board('ninja')!.tempSneaky,isFalse);
      });
    }
  });
}
