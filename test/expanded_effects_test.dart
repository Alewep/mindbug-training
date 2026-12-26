import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  setUpAll(()async{data=GameData.parse(await rootBundle.loadString('data/snapshots/v3.json'));});
  Unit u(String id,String def,{int tokens=0,bool spent=false})=>Unit(id,data.cards[def]!,tokens:tokens,spent:spent);
  Game position(Side a,Side b,{List<Unit> unused=const[]})=>Game.position(data.cards,[a,b],unused:unused);
  test('Jardinier : défausse avant blocage, sans coût en octonite',(){
    final g=position(Side()..board.addAll([u('j','sardine',tokens:1),u('a','chou',tokens:1)]),
      Side()..hand.addAll([u('x','ninja'),u('y','haricoide')])..board.add(u('z','sentinelle')));
    g.apply(const Move('attack','j'));expect(g.phase,'garden_discard');expect(g.actor,1);
    g.apply(const Move('discard','x'));g.apply(const Move('discard','y'));
    expect(g.sides[1].discard.length,2);expect(g.board('j')!.tokens,1);expect(g.phase,'block');
  });
  test('Kleptos : vol au hasard reproductible, aucune carte créée',(){
    final g=position(Side()..board.add(u('k','klepto')),Side()..board.add(u('p','pom_bot'))..hand.add(u('x','haricoide')));
    g.apply(const Move('attack','k'));g.apply(const Move('block','p'));
    final a=g.after(const Move('death','k')),b=g.after(const Move('death','k'));
    expect(a.key,b.key);expect(a.sides[0].hand.single.uid,'x');expect(a.sides[1].hand,isEmpty);
  });
  test('Lance-maïssile : révélation facultative, un mot-clé commun suffit',(){
    final g=position(Side()..hand.addAll([u('l','lance_maissi'),u('r','haricoide')]),
      Side()..bugs=0..board.addAll([u('x','haricoide'),u('y','sentinelle')]));
    g.apply(const Move('play','l'));expect(g.phase,'reveal_wipe');
    final skipped=g.after(const Move('skip'));expect(skipped.board('x'),isNotNull);
    g.apply(const Move('reveal','r'));expect(g.board('x'),isNull);expect(g.board('y'),isNotNull);
    expect(g.sides[0].hand.single.uid,'r');
  });
  test('Moine : joue depuis la défausse adverse sans second Mindbug',(){
    final g=position(Side()..hand.add(u('m','moine')),
      Side()..discard.add(u('p','pom_bot',tokens:2,spent:true))..board.add(u('z','sentinelle')));
    g.apply(const Move('play','m'));g.apply(const Move('accept'));expect(g.phase,'revive_death');
    g.apply(const Move('revive','p'));expect(g.owner('p'),0);expect(g.board('p')!.tokens,0);
    expect(g.board('p')!.spent,isFalse);expect(g.sides[1].bugs,2);expect(g.phase,'turn');
  });
  test('Figue : revient en main et joue une carte adverse, effet Jouer résolu',(){
    final g=position(Side()..hp=2..board.add(u('f','figue',tokens:2)),
      Side()..hand.add(u('h','haricoide'))..board.add(u('z','sentinelle')));
    g.apply(const Move('action','f'));expect(g.sides[0].hand.single.uid,'f');
    expect(g.sides[0].hand.single.tokens,0);expect(g.owner('h'),0);
    expect(g.sides[0].hp,3);expect(g.sides[1].hp,2);expect(g.sides[1].bugs,2);
  });
  test('Kiwaïe : coût obligatoire, retour de défausse avant blocage',(){
    final g=position(Side()..board.add(u('k','kiwaie',tokens:1))..discard.add(u('d','chou',spent:true)),
      Side()..board.add(u('z','sentinelle')));
    g.apply(const Move('attack','k'));expect(g.phase,'paid_recover');expect(g.board('k')!.tokens,0);
    g.apply(const Move('recover','d'));expect(g.sides[0].hand.single.uid,'d');
    expect(g.sides[0].hand.single.spent,isFalse);expect(g.phase,'block');
  });
  test('Copie Jouer : effet de Haricoïde sans jouer la carte révélée',(){
    final g=position(Side()..hp=2..hand.addAll([u('o','objet_fruite'),u('h','haricoide')]),
      Side()..bugs=0..board.add(u('z','sentinelle')));
    g.apply(const Move('play','o'));expect(g.phase,'copy_play');g.apply(const Move('reveal','h'));
    expect(g.sides[0].hp,3);expect(g.sides[1].hp,2);expect(g.sides[0].hand.single.uid,'h');
  });
  test('Grenade : Détruit cible uniquement un ennemi avec octonite',(){
    final g=position(Side()..board.add(u('g','grenade')),Side()..board.addAll([
      u('b','vannihile'),u('x','sentinelle',tokens:1),u('y','haricoide')]));
    g.apply(const Move('attack','g'));g.apply(const Move('block','b'));g.apply(const Move('death','g'));
    expect(g.legal(),[const Move('destroy_target','x')]);g.apply(const Move('destroy_target','x'));
    expect(g.board('x'),isNull);expect(g.board('y'),isNotNull);
  });
  test('Psycho : coût exact de deux cartes, contrôle sans rejouer la cible',(){
    final g=position(Side()..hand.addAll([u('p','psycho'),u('a','chou'),u('b','ninja')]),
      Side()..bugs=0..board.addAll([u('x','vannihile',tokens:2,spent:true),u('y','sentinelle')]));
    g.apply(const Move('play','p'));expect(g.phase,'discard_control');
    expect(g.legal(),contains(const Move('skip')));
    g.apply(const Move('discard_pair','a','b'));expect(g.sides[0].discard.length,2);
    g.apply(const Move('control','x'));expect(g.owner('x'),0);
    expect(g.board('x')!.spent,isTrue);expect(g.board('x')!.tokens,2);
  });
  test('Portail : pioche dans la réserve, pas dans la pioche personnelle',(){
    final g=position(Side()..board.add(u('p','portail',tokens:1))..deck.add(u('d','chou')),
      Side()..board.add(u('z','sentinelle')),unused:[u('r','vannihile')]);
    g.apply(const Move('attack','p'));expect(g.sides[0].hand.single.uid,'r');
    expect(g.sides[0].deck.single.uid,'d');expect(g.unused,isEmpty);expect(g.board('p')!.tokens,0);
  });
  test('Marmite : jeton avant combat, perte de vie selon jetons à sa destruction',(){
    final g=position(Side()..board.add(u('m','marmite',tokens:1)),
      Side()..board.add(u('b','vannihile')));
    g.apply(const Move('attack','m'));g.apply(const Move('token','m'));
    g.apply(const Move('block','b'));g.apply(const Move('death','m'));expect(g.sides[1].hp,1);
  });
  test('Orange : cible avec octonite et transfert de son état',(){
    final g=position(Side()..board.add(u('o','orange',tokens:1)),
      Side()..board.addAll([u('x','vannihile',tokens:2,spent:true),u('y','sentinelle')]));
    expect(g.legal(),contains(const Move('action','o','x')));
    expect(g.legal(),isNot(contains(const Move('action','o','y'))));
    g.apply(const Move('action','o','x'));expect(g.owner('x'),0);expect(g.board('o')!.tokens,0);
    expect(g.board('x')!.tokens,2);expect(g.board('x')!.spent,isTrue);
  });
  test('Réserve cachée : échantillonnage conserve les 46 cartes et les identités uniques',(){
    final g=Game.start(data,data.rotations['online_capture']!,seed:5,trainingSubset:true);
    final sample=GameObservation.fromGame(g,g.actor).sample(Random(7));
    final all=[...sample.unused,for(final s in sample.sides)...[...s.hand,...s.deck,...s.board,...s.discard]];
    expect(all.length,46);expect(all.map((c)=>c.uid).toSet().length,46);expect(sample.unused.length,26);
    final counts=<String,int>{};for(final c in all){counts.update(c.def.id,(n)=>n+1,ifAbsent:()=>1);}
    expect(counts,g.pool);
  });
  test('Parties aléatoires : conservation des cartes et décisions légales',(){
    final random=Random(81);
    for(int seed=0;seed<50;seed++){
      final g=Game.start(data,data.rotations['online_capture']!,seed:seed,trainingSubset:true);
      for(int step=0;step<500&&g.winner<0;step++){
        final moves=g.legal();expect(moves,isNotEmpty);
        g.apply(moves[random.nextInt(moves.length)]);
        final all=[...g.unused,if(g.pending!=null)g.pending!,for(final s in g.sides)...[...s.hand,...s.deck,...s.board,...s.discard]];
        expect(all.length,46);expect(all.map((c)=>c.uid).toSet().length,46);
      }
    }
  });
}
