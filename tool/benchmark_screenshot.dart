import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../lib/data/game_data.dart';
import '../lib/engine/game_engine.dart';
import '../lib/ai/neural_model.dart';
import '../lib/ai/search.dart';

void main(List<String> args){
  final job=int.parse(args.single);
  if(job<0||job>=8)throw ArgumentError('Expected job 0–7');
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final models={for(final id in ['small','deep','mlp-g2-s','mlp-g2-l']) id:NeuralModel(jsonDecode(File('assets/models/eval_$id.json').readAsStringSync()) as Map<String,dynamic>)};
  final rows=<Map<String,dynamic>>[];
  final entry=models.entries.elementAt(job~/2),q=job.isOdd;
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
    for(final requested in [1,3,5,7,9]){
      final a=analyzePosition(AnalysisRequest(obs,model:entry.value,depth:requested,millis:null,seed:18000+variant,worlds:4,quiescence:q,maxNodes:requested<=5?1000000:20000000));
      final traces=<Map<String,dynamic>>[];
      if(variant==0&&requested>=5&&a.depth==requested){
        final rng=Random(18000+variant);
        final worlds=List.generate(4,(_)=>obs.sample(rng));
        final drone=obs.legal.firstWhere((m)=>m.kind=='attack'&&g.card(m.a)?.def.id=='olive_drones');
        for(final root in {a.best.move,drone}){
          final lines=[for(final world in worlds)benchmarkPrincipalLine(world,0,root,requested,entry.value.score,q,maxNodes:5000000)];
          final complete=lines.every((l)=>l['status']=='verified');
          final expected=a.forMove(root)!.score;
          final mean=complete?lines.fold<double>(0,(sum,l)=>sum+(l['value'] as double))/4:null;
          traces.add({'root':g.label(root),'expected':expected,'mean':mean,'verified':complete&&(mean!-expected).abs()<1e-9,'worlds':lines});
        }
      }
      rows.add({'variant':variant,'requested_depth':requested,'traces':traces,'model':entry.key,'quiescence':q,'sixth':own.hand.last.def.id,'discard':own.discard.map((c)=>c.def.id).toList(),
        'depth':a.depth,'ms':a.elapsedMs,'nodes':a.nodes,'q_nodes':a.quiescenceNodes,
        'best':g.label(a.best.move),'actions':[for(final e in a.actions){'kind':e.move.kind,'card':g.card(e.move.a)?.def.id,'label':g.label(e.move),'percent':e.percent}]});
    }
    stdout.writeln('Variant $variant done, job $job');
    final report={'job':job,'variants':24,'worlds':4,'requested_depths':[1,3,5,7,9],'budget_ms':null,'max_nodes_shallow':1000000,'max_nodes_deep':20000000,'rows':rows};
    File('screenshot_depth_$job.json').writeAsStringSync(jsonEncode(report));
  }
}
