import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import '../../engine/game_engine.dart';
import 'neural_features.dart';

class NeuralModel{
  final int dataRevision,rotationRevision;
  final String rotationId;
  final Map<String,int> pool;
  final List<String> tokens,phases;
  final List<double> scales;
  final List<int> arch;
  final List<Float64List> weights=[],biases=[];
  late final Map<String,int> index;
  int calls=0,micros=0;
  final Stopwatch _clock=Stopwatch()..start();
  late final List<Float64List> _activations;
  late final Map<String,int> _phaseIndex;
  NeuralModel(Map<String,dynamic> j):
    dataRevision=j['data_revision'] as int,rotationRevision=j['rotation_revision'] as int,
    rotationId=j['rotation_id'] as String,pool=Map<String,int>.unmodifiable(Map<String,int>.from(j['pool'] as Map)),
    tokens=List<String>.from(j['tokens']),phases=List<String>.from(j['phases']),
    scales=(j['stat_scale'] as List).map((x)=>(x as num).toDouble()).toList(),
    arch=List<int>.from(j['architecture']){
    index={for(int i=0;i<tokens.length;i++)tokens[i]:i};
    if(j['schema']!=3||j['rules_version']!=neuralRulesVersion||j['activation']!='relu_sigmoid'||
       arch.length<3||arch.length>6||arch.any((v)=>v<1||v>2048)||
       arch.first!=scales.length+phases.length+17*tokens.length||arch.last!=1||
       tokens.toSet().length!=tokens.length||tokens.length!=pool.length||!tokens.every(pool.containsKey)||
       jsonEncode(j['stat_names'])!=jsonEncode(statNames)||
       jsonEncode(phases)!=jsonEncode(neuralPhases)||jsonEncode(scales)!=jsonEncode(neuralStatScale)||
       jsonEncode(j['zones'])!=jsonEncode(['hand','ownDiscard','oppDiscard','pending','source','ownBoard','oppBoard']))throw StateError('Incompatible model');
    final w=j['weights'] as List;
    if(w.length!=2*(arch.length-1))throw StateError('Weight count mismatch');
    for(int l=0;l<arch.length-1;l++){
      final rows=w[l*2] as List;
      final b=(w[l*2+1] as List).single as List;
      if(rows.length!=arch[l]||rows.any((row)=>(row as List).length!=arch[l+1])||b.length!=arch[l+1])throw StateError('Shape mismatch');
      weights.add(Float64List.fromList([for(final row in rows)for(final x in row as List)(x as num).toDouble()]));
      biases.add(Float64List.fromList(b.map((x)=>(x as num).toDouble()).toList()));
      if(weights.last.length!=arch[l]*arch[l+1]||weights.last.any((x)=>!x.isFinite)||biases.last.any((x)=>!x.isFinite))throw StateError('Shape mismatch');
    }
    _activations=[for(final n in arch.skip(1))Float64List(n)];
    _phaseIndex={for(int i=0;i<phases.length;i++)phases[i]:i};
  }
  bool compatible(int revision,String rotation,int rotationRev,Map<String,int> copies)=>
    revision==dataRevision&&rotation==rotationId&&rotationRev==rotationRevision&&copies.length==pool.length&&pool.entries.every((e)=>copies[e.key]==e.value);
  bool compatibleGame(Game g)=>compatible(g.dataRevision,g.rotationId,g.rotationRevision,g.pool);
  /// The first layer is linear: accumulate only nonzero feature contributions
  /// directly from the position, without JSON-shaped objects, sorting or a sparse map.
  /// The scratch buffers belong to this model instance (one isolate per search).
  double score(Game g,int p){
    if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
    final started=_clock.elapsedMicroseconds;
    final own=g.sides[p],opp=g.sides[1-p],n=tokens.length;
    final a=_activations.first,w=weights.first,hidden=a.length;
    a.setAll(0,biases.first);
    void add(int i,double value){
      if(value==0)return;
      final k=i*hidden;
      for(int j=0;j<hidden;j++){a[j]+=value*w[k+j];}
    }
    void stat(int i,int value)=>add(i,value/scales[i]);
    stat(0,own.hp);stat(1,own.bugs);stat(2,own.hand.length);stat(3,own.deck.length);
    stat(4,own.board.length);stat(5,own.discard.length);
    stat(6,opp.hp);stat(7,opp.bugs);stat(8,opp.hand.length);stat(9,opp.deck.length);
    stat(10,opp.board.length);stat(11,opp.discard.length);
    stat(12,g.active==p?1:0);stat(13,g.actor==p?1:0);stat(14,g.turn);
    stat(15,g.queue.isEmpty?0:g.queue.first.n);stat(16,g.unused.length);
    stat(17,opp.hand.length+own.deck.length+opp.deck.length+g.unused.length);
    final ph=_phaseIndex[g.phase];if(ph!=null)add(scales.length+ph,1);
    final off=scales.length+phases.length;
    for(final c in own.hand){add(off+index[c.def.id]!,1);}
    for(final c in own.discard){add(off+n+index[c.def.id]!,1);}
    for(final c in opp.discard){add(off+2*n+index[c.def.id]!,1);}
    if(g.pending!=null)add(off+3*n+index[g.pending!.def.id]!,1);
    if(g.queue.isNotEmpty&&g.queue.first.id.isNotEmpty){
      final id=g.queue.first.id;
      // Only public zones and the evaluating player's hand are observable.
      Unit? source;
      for(final c in own.hand){if(c.uid==id){source=c;break;}}
      source??=g.board(id);
      if(source==null){
        for(final side in g.sides){for(final c in side.discard){if(c.uid==id){source=c;break;}}if(source!=null)break;}
      }
      if(source==null&&g.pending?.uid==id)source=g.pending;
      if(source!=null)add(off+4*n+index[source.def.id]!,1);
    }
    for(int i=0;i<2;i++){
      final player=i==0?p:1-p;
      final board=g.sides[player].board,enemy=g.sides[1-player].board;
      int boost=0;bool suppress=false;
      for(final c in board){if(c.def.mechanic=='boost_allies')boost+=c.tokens;}
      for(final c in enemy){if(c.def.mechanic=='suppress_keywords'){suppress=true;break;}}
      for(final c in board){
        final k=off+5*n+i*6*n+index[c.def.id]!*6;
        add(k,1);
        add(k+1,(c.def.power+c.bonus+boost-(c.def.mechanic=='boost_allies'?c.tokens:0))/10);
        add(k+2,c.tokens/3);
        if(c.spent)add(k+3,1);
        if(suppress&&c.tokens>0)add(k+4,1);
        if(c.tempSneaky)add(k+5,1);
      }
    }
    for(int j=0;j<a.length;j++){if(a[j]<0)a[j]=0;}
    for(int l=1;l<weights.length;l++){
      final prev=_activations[l-1],next=_activations[l],matrix=weights[l],width=next.length;
      next.setAll(0,biases[l]);
      for(int i=0;i<prev.length;i++){
        final v=prev[i];if(v==0)continue;
        final k=i*width;
        for(int j=0;j<width;j++){next[j]+=v*matrix[k+j];}
      }
      if(l<weights.length-1){for(int j=0;j<width;j++){if(next[j]<0)next[j]=0;}}
    }
    calls++;micros+=_clock.elapsedMicroseconds-started;
    return (2/(1+exp(-_activations.last.single.clamp(-30,30)))-1).clamp(-.99,.99).toDouble();
  }
}
