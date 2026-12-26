import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/neural_model.dart';
import 'package:mindbug_training/ai/search.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  late NeuralModel model;
  setUpAll(()async{
    data=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),
      [await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
    model=NeuralModel(jsonDecode(await rootBundle.loadString('assets/models/eval_small.json')) as Map<String,dynamic>);
  });
  Unit u(String id,String card)=>Unit(id,data.cards[card]!);
  bool quiet(Game g)=>g.winner>=0||g.phase=='turn';
  double exact(Game g,int p,int depth,PositionScore score,[int guard=64]){
    if(g.winner>=0||(depth<=0&&quiet(g)))return score(g,p);
    if(guard==0)throw StateError('Unexpected infinite resolution');
    final values=g.legal().map((m)=>exact(g.after(m),p,max(0,depth-1),score,guard-1));
    return g.actor==p?values.reduce(max):values.reduce(min);
  }
  test('Play effect completes through revive choice at nominal P1',(){
    final g=Game.position(data.cards,[
      Side()..hand.addAll([u('monk','cinnamon_monk'),u('other','vanilla_annihilator')])
        ..discard.add(u('bot','apple_bot')),
      Side()..bugs=0..hand.add(u('enemy','space_whale')),
    ]);
    final pending=g.after(const Move('play','monk'));
    expect(pending.phase,'revive_death');
    double score(Game state,int p){
      expect(quiet(state),isTrue,reason:'Never evaluate a pending Play effect');
      return state.sides[0].board.any((c)=>c.def.id=='apple_bot') ? .8 :0.0;
    }
    final r=sampledDecision(GameObservation.fromGame(g,0),0,1,Random(9),score,
      worlds:1,iterative:true,quiescence:true);
    expect(r.move,const Move('play','monk'));
    expect(r.score,.8);expect(r.depth,1);expect(r.quiescenceNodes,greaterThan(0));
  });
  test('Frenzy and blocker decisions complete before static evaluation',(){
    final g=Game.position(data.cards,[
      Side()..board.add(u('leeks','mutant_leeks'))..hand.add(u('other','vanilla_annihilator')),
      Side()..hp=2..bugs=0..hand.add(u('enemy','space_whale')),
    ]);
    double score(Game state,int p){
      expect(quiet(state),isTrue);
      return state.winner==0?1:state.winner==1?-1:0;
    }
    final r=sampledDecision(GameObservation.fromGame(g,0),0,1,Random(1),score,
      worlds:1,iterative:true,quiescence:true);
    expect(r.move,const Move('attack','leeks'));
    expect(r.score,1);expect(r.quiescenceNodes,greaterThan(0));
  });
  test('Mindbug remains an adversarial branch, including return to the same active player',(){
    final g=Game.position(data.cards,[
      Side()..hand.addAll([u('bot','apple_bot'),u('whale','space_whale')]),
      Side()..bugs=1..hand.add(u('enemy','vanilla_annihilator')),
    ]);
    double score(Game state,int p){
      expect(quiet(state),isTrue);
      return state.sides[0].board.any((c)=>c.def.id=='apple_bot') ? .9 :
        state.sides[1].board.any((c)=>c.def.id=='apple_bot')?-.9:0;
    }
    final r=sampledDecision(GameObservation.fromGame(g,0),0,1,Random(2),score,
      worlds:1,iterative:true,quiescence:true);
    expect(r.move,const Move('play','whale'));
    expect(r.score,0);
  });
  test('All root analysis scores equal exhaustive quiescence, hidden-state invariant',(){
    final g=Game.start(data,data.rotations['online_capture']!,seed:131,trainingSubset:true);
    final p=g.actor,obs=GameObservation.fromGame(g,p),key=g.key;
    final a=analyzePosition(AnalysisRequest(obs,model:model,depth:2,millis:10000,seed:42));
    expect(a.depth,2);expect(a.actions.length,g.legal().length);
    final rng=Random(42),worlds=List.generate(4,(_)=>obs.sample(rng));
    for(final e in a.actions){
      final expected=worlds.fold<double>(0,(sum,w)=>sum+exact(w.after(e.move),p,1,model.score))/4;
      expect(e.score,closeTo(expected,1e-10));
    }
    final swap=g.clone(),h=swap.sides[1-p].hand,d=swap.sides[p].deck;
    final x=h.first;h[0]=d.first;d[0]=x;
    final b=analyzePosition(AnalysisRequest(GameObservation.fromGame(swap,p),model:model,depth:2,millis:10000,seed:42));
    for(final e in a.actions){expect(b.forMove(e.move)!.score,closeTo(e.score,1e-10));}
    expect(g.key,key);
    expect(()=>analyzePosition(AnalysisRequest(obs,model:model,depth:5,millis:0)),throwsStateError);
    final fallback=sampledDecision(obs,p,5,Random(1),model.score,millis:0,iterative:true,quiescence:true);
    expect(fallback.depth,0);expect(g.legal(),contains(fallback.move));
  });
}
