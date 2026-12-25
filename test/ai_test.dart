import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/search.dart';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  setUpAll(()async{data=GameData.parse(await rootBundle.loadString('data/snapshots/v1.json'));});
  test('Minimax choisit la victoire immédiate',(){
    final a=Side()..board.add(Unit('a',data.cards['poireaux']!));
    final b=Side()..hp=1;
    final g=Game.position(data.cards,[a,b]);
    final result=search(SearchRequest.full(g,player:0,depth:5,millis:1000));
    expect(result.move,const Move('attack','a'));
    expect(result.score,100000);
  });
  test('Observation ignore la composition et l’ordre cachés',(){
    final g=Game.start(data,data.rotations.values.first,trainingSubset:true,seed:9);
    final altered=g.clone();
    final h=altered.sides[1].hand,d=altered.sides[0].deck;
    final tmp=h[0];h[0]=d[0];d[0]=tmp;
    final a=GameObservation.fromGame(g,0).sample(Random(5));
    final b=GameObservation.fromGame(altered,0).sample(Random(5));
    expect(a.key,b.key);
  });
  test('Recherche cachée retourne une action légale',(){
    final g=Game.start(data,data.rotations.values.first,trainingSubset:true,seed:4);
    final p=g.actor;
    final result=search(SearchRequest.hidden(GameObservation.fromGame(g,p),player:p,depth:3,millis:500,seed:3));
    expect(g.legal().contains(result.move),isTrue);
  });
  test('Parties aléatoires sans action illégale',(){
    final rng=Random(8);
    for(int i=0;i<12;i++){
      var g=Game.start(data,data.rotations.values.first,trainingSubset:true,seed:i);
      int steps=0;
      while(g.winner<0&&steps++<500){
        final moves=g.legal();expect(moves,isNotEmpty);
        g=g.after(moves[rng.nextInt(moves.length)]);
      }
      expect(g.winner,greaterThanOrEqualTo(0));
    }
  });
}
