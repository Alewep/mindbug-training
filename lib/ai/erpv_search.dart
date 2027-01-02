import 'dart:math';
import '../engine/game_engine.dart';
import 'erpv_features.dart';
import 'erpv_model.dart';
import 'search.dart';

class _ErpvArm{int visits=0;double total=0;}
class _ErpvNode{
  final arms=<String,_ErpvArm>{};
  final Map<String,double> priors;
  _ErpvNode(this.priors);
}
/// Root-sampled information-set PUCT. No extra worlds for prior calculation.
({SearchResult result,int iterations,int depthSum}) erpvPuct(GameObservation obs,int player,ErpvNet model,{required int seed,int depth=25,int? millis,int cap=600,double cpuct=1.35,bool guided=true,void Function(List<double>)? onRootVisits}){
  final random=Random(seed),watch=Stopwatch()..start(),roots=obs.legal;
  if(roots.isEmpty)throw StateError('Empty root');
  final tree=<String,_ErpvNode>{};
  String? rootKey;final rootKeys=<Move,String>{};
  int iterations=0,nodes=0,maxDepth=0,depthSum=0;
  bool expired()=>millis!=null&&watch.elapsedMilliseconds>=millis;
  while(iterations<cap&&nodes<1000000&&!expired()){
    final g=obs.sample(random);rootKey??=informationKey(g,g.actor);
    for(final m in roots){rootKeys[m]=informationMove(g,m);}
    final path=<_ErpvArm>[];
    for(int ply=0;ply<depth&&g.winner<0&&nodes<1000000&&!expired();ply++){
      final legal=g.legal();if(legal.isEmpty)break;
      final key=informationKey(g,g.actor);
      final choices=<String,Move>{};for(final m in legal){choices.putIfAbsent(informationMove(g,m),()=>m);}
      final node=tree.putIfAbsent(key,(){
        final priors=<String,double>{};
        if(guided){
          final enc=erpvEncode(g,g.actor),prob=model.infer(enc.data).policy;
          for(int i=0;i<enc.moves.length;i++){
            final k=informationMove(g,enc.moves[i]);priors.update(k,(v)=>v+prob[i],ifAbsent:()=>prob[i]);
          }
        }else{for(final k in choices.keys){priors[k]=1/choices.length;}}
        return _ErpvNode(priors);
      });
      if(expired())break;
      for(final k in choices.keys){node.arms.putIfAbsent(k,()=>_ErpvArm());}
      final visits=choices.keys.fold<int>(0,(s,k)=>s+node.arms[k]!.visits);
      final mass=choices.keys.fold<double>(0,(s,k)=>s+(node.priors[k]??0));
      final sign=g.actor==player?1:-1,order=choices.keys.toList()..shuffle(random);
      var chosen=order.first,best=double.negativeInfinity;
      for(final k in order){
        final arm=node.arms[k]!,q=arm.visits==0?0:sign*arm.total/arm.visits;
        final p=mass>0?(node.priors[k]??0)/mass:1/choices.length;
        final v=q+cpuct*p*sqrt(max(1,visits))/(1+arm.visits);
        if(v>best){best=v;chosen=k;}
      }
      final arm=node.arms[chosen]!;path.add(arm);nodes++;g.applyLegal(choices[chosen]!);
      if(arm.visits==0)break;
    }
    if(path.isEmpty||expired())break;
    final v=model.score(g,player);
    if(expired())break;
    for(final a in path){a.visits++;a.total+=v;}
    iterations++;depthSum+=path.length;maxDepth=max(maxDepth,path.length);
  }
  final root=tree[rootKey];var best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final a=root?.arms[rootKeys[m]];
    if(a!=null&&a.visits>0&&a.visits>count){count=a.visits;best=m;value=a.total/a.visits;}
  }
  if(onRootVisits!=null){
    final multiplicity=<String,int>{};
    for(final m in roots){final k=rootKeys[m];if(k!=null)multiplicity.update(k,(v)=>v+1,ifAbsent:()=>1);}
    onRootVisits([for(final m in roots)(root?.arms[rootKeys[m]]?.visits??0)/(multiplicity[rootKeys[m]]??1)]);
  }
  return (result:SearchResult(best,value,nodes,maxDepth,'ERPV PUCT'),iterations:iterations,depthSum:depthSum);
}
