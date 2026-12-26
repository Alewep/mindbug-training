import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import '../engine/game_engine.dart';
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
  }
  bool compatible(int revision,String rotation,int rotationRev,Map<String,int> copies)=>
    revision==dataRevision&&rotation==rotationId&&rotationRev==rotationRevision&&copies.length==pool.length&&pool.entries.every((e)=>copies[e.key]==e.value);
  bool compatibleGame(Game g)=>compatible(g.dataRevision,g.rotationId,g.rotationRevision,g.pool);
  double score(Game g,int p){
    if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
    final timer=Stopwatch()..start();
    final s=encode(g,p),x=<int,double>{};
    void put(int k,double v){if(v!=0)x.update(k,(a)=>a+v,ifAbsent:()=>v);}
    final stats=s['stats'] as List;
    for(int i=0;i<scales.length;i++){put(i,(stats[i] as num)/scales[i]);}
    final ph=phases.indexOf(s['phase'] as String);
    if(ph>=0)put(scales.length+ph,1);
    int off=scales.length+phases.length,n=tokens.length;
    for(final z in ['hand','ownDiscard','oppDiscard','pending','source']){
      final v=s[z];
      final cards=v is List?v:v==null?const[]:[v];
      for(final t in cards){put(off+index[t]!,1);}
      off+=n;
    }
    for(final z in ['ownBoard','oppBoard']){
      for(final row in s[z] as List){
        final k=off+index[row[0]]!*6;
        put(k,1);put(k+1,(row[1] as num)/10);put(k+2,(row[2] as num)/3);
        for(int i=3;i<6;i++)put(k+i,(row[i] as num).toDouble());
      }
      off+=6*n;
    }
    var a=Float64List.fromList(biases[0]);
    final w=weights[0];
    for(final e in x.entries){
      final k=e.key*arch[1];
      for(int j=0;j<a.length;j++){a[j]+=e.value*w[k+j];}
    }
    for(int j=0;j<a.length;j++){a[j]=max(0.0,a[j]);}
    for(int l=1;l<weights.length;l++){
      final b=Float64List.fromList(biases[l]),w=weights[l];
      for(int i=0;i<a.length;i++){
        if(a[i]==0)continue;
        final k=i*b.length;
        for(int j=0;j<b.length;j++){b[j]+=a[i]*w[k+j];}
      }
      if(l<weights.length-1){for(int j=0;j<b.length;j++){b[j]=max(0.0,b[j]);}}
      a=b;
    }
    calls++;micros+=timer.elapsedMicroseconds;
    return (2/(1+exp(-a.single.clamp(-30,30)))-1).clamp(-.99,.99).toDouble();
  }
}
