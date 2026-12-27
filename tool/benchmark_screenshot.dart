import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../lib/data/game_data.dart';
import '../lib/engine/game_engine.dart';
import '../lib/ai/neural_model.dart';
import '../lib/ai/search.dart';

void main(){
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final models={for(final id in ['small','deep','mlp-g2-s','mlp-g2-l']) id:NeuralModel(jsonDecode(File('assets/models/eval_$id.json').readAsStringSync()) as Map<String,dynamic>)};
  final rows=<Map<String,dynamic>>[];
  // Screenshot: turn 7, player 1 HP/2 bugs, AI 3 HP/0 bugs.
  // Six-card hand, of which five visible; own two discard identities unknown.
  // These are plausible reconstructions, not the historical game.
  for(int variant=0;variant<24;variant++){
    final g=Game.start(data,rotation,seed:1,trainingSubset:true);
    final bag=<Unit>[for(final side in g.sides)...side.hand,...g.sides[0].deck,...g.sides[1].deck,...g.unused];
    final own=g.sides[0],opp=g.sides[1];
    for(final s in g.sides){s.hand.clear();s.deck.clear();s.board.clear();s.discard.clear();}
    g.unused.clear();
    Unit take(String id){
      final i=bag.indexWhere((c)=>c.def.id==id);
      if(i<0)throw StateError('Missing $id');
      return bag.removeAt(i);
    }
    own.hp=1;own.bugs=2;opp.hp=3;opp.bugs=0;
    own.board.add(take('olive_drones'));
    opp.board.addAll([take('vanilla_annihilator'),take('melon_master')]);
    own.hand.addAll([for(final id in ['peach_guardian','eighth_gardener','cinnamon_monk','bionic_cauliflower','grape_sentinel'])take(id)]);
    bag.shuffle(Random(57100+variant));
    Unit next()=>bag.removeLast();
    own.hand.add(next());own.discard.addAll([next(),next()]);
    for(int i=0;i<5;i++){opp.hand.add(next());}
    for(int i=0;i<4;i++){opp.deck.add(next());}
    g.unused.addAll(bag);g.active=0;g.turn=7;g.queue..clear()..add(const Task('turn',0));
    final obs=GameObservation.fromGame(g,0);
    for(final entry in models.entries)for(final q in [false,true]){
      final a=analyzePosition(AnalysisRequest(obs,model:entry.value,depth:5,millis:null,seed:18000+variant,worlds:4,quiescence:q));
      rows.add({'variant':variant,'model':entry.key,'quiescence':q,'sixth':own.hand.last.def.id,'discard':own.discard.map((c)=>c.def.id).toList(),
        'depth':a.depth,'ms':a.elapsedMs,'nodes':a.nodes,'q_nodes':a.quiescenceNodes,
        'best':g.label(a.best.move),'actions':[for(final e in a.actions){'kind':e.move.kind,'card':g.card(e.move.a)?.def.id,'label':g.label(e.move),'percent':e.percent}]});
    }
  }
  final report={'variants':24,'worlds':4,'requested_depth':5,'budget_ms':null,'rows':rows};
  File('screenshot_benchmark.json').writeAsStringSync(jsonEncode(report));
  stdout.writeln('SCREENSHOT_RESULT ${jsonEncode(report)}');
}
