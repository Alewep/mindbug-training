import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../lib/data/game_data.dart';
import '../lib/engine/game_engine.dart';
import '../lib/ai/neural_model.dart';
import '../lib/ai/search.dart';

void main(List<String> args){
  final variant=int.parse(args.single);
  if(variant<0||variant>=24)throw ArgumentError('Expected variant 0–23');
  const cap=200000000;
  final data=GameData.fromParts(File('data/cards/catalog.json').readAsStringSync(),
    [File('data/rotations/online_capture.json').readAsStringSync()],revision:4);
  final rotation=data.rotations['online_capture']!;
  final model=NeuralModel(jsonDecode(File('assets/models/eval_mlp-g2-s.json').readAsStringSync()) as Map<String,dynamic>);
  final rows=<Map<String,dynamic>>[];
  // Screenshot: turn 7, player 1 HP/2 bugs, AI 3 HP/0 bugs.
  // Six-card hand, of which five visible; own two discard identities unknown.
  // These are plausible reconstructions, not the historical game.
  {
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
    final prefix=<String>[];
    void save(){
      File('p25_$variant.json').writeAsStringSync(jsonEncode({'variant':variant,'model':'mlp-g2-s','q':true,'max_nodes':cap,'worlds':4,'rows':rows,'prefix':prefix}));
    }
    void analyze(Game state,String position,int offset){
      final obs=GameObservation.fromGame(state,0);
      final a=analyzePosition(AnalysisRequest(obs,model:model,depth:25-offset,millis:null,seed:18000+variant,worlds:4,quiescence:true,maxNodes:cap),
        onHorizon:(d,moves,scores,nodes,ms){
          final actions=[for(int i=0;i<moves.length;i++){'kind':moves[i].kind,'card':state.card(moves[i].a)?.def.id,'label':state.label(moves[i]),'score':scores[i]}];
          actions.sort((a,b)=>(b['score'] as double).compareTo(a['score'] as double));
          rows.add({'position':position,'local_depth':d,'total_depth':d+offset,'nodes':nodes,'ms':ms,'actions':actions});
          if(d+offset>=9)stdout.writeln('HORIZON '+jsonEncode({'variant':variant,...rows.last}));
          save();
        });
      stdout.writeln('FINAL '+jsonEncode({'variant':variant,'position':position,'total_depth':a.depth+offset,'nodes':a.nodes,'ms':a.elapsedMs}));
    }
    // Force the hypothesized public sequence, NOT an optimal opponent claim.
    var branch=g;
    void play(String kind,[String? card]){
      final m=branch.legal().firstWhere((m)=>m.kind==kind&&(card==null||branch.card(m.a)?.def.id==card));
      prefix.add(branch.label(m));
      branch=branch.after(m);
    }
    play('attack','olive_drones');
    play('pass');
    play('attack','vanilla_annihilator');
    play('block','olive_drones');
    play('death','olive_drones');
    play('play','cinnamon_monk');
    if(branch.phase!='revive_death'||branch.actor!=0)throw StateError('Expected revive choice');
    if(!branch.legal().any((m)=>m.kind=='revive'&&branch.card(m.a)?.def.id=='olive_drones'))throw StateError('Drones not available');
    // Six explicit decisions already played: P15/P25 correspond to local P9/P19.
    analyze(branch,'revive',prefix.length);
    analyze(g,'initial',0);
    save();
  }
}
