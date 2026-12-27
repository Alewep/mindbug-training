part of '../search.dart';

class _Arm {
  int visits=0,available=0;
  double total=0;
}
/// Information-set tree, with root determinizations sampled from the sanitized observation.
/// Each node uses the acting player's observation, not the complete hidden state.
/// Experimental: root sampling does not re-determinize at opponent nodes.
SearchResult hiddenSearch(SearchRequest r){
  final obs=r.observation!,random=Random(r.seed),watch=Stopwatch()..start();
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  final tree=<String,Map<String,_Arm>>{};
  int iterations=0,nodes=0,qNodes=0;
  String? rootKey;
  final rootMoveKeys=<Move,String>{};
  while(iterations<600&&nodes<1000000&&(r.millis==null||watch.elapsedMilliseconds<r.millis!)){
    final g=obs.sample(random);
    rootKey??=informationKey(g,g.actor);
    for(final m in roots){rootMoveKeys[m]=informationMove(g,m);}
    final path=<_Arm>[];
    for(int ply=0;ply<max(8,r.depth*3)&&g.winner<0;ply++){
      final moves=g.legal();if(moves.isEmpty)break;
      final key=informationKey(g,g.actor);
      final node=tree.putIfAbsent(key,()=>{});
      final choices=<String,Move>{};
      for(final m in moves){choices.putIfAbsent(informationMove(g,m),()=>m);}
      for(final k in choices.keys){node.putIfAbsent(k,()=>_Arm()).available++;}
      final sign=g.actor==r.player?1.0:-1.0;
      final unvisited=choices.keys.where((k)=>node[k]!.visits==0).toList();
      String chosen;
      if(unvisited.isNotEmpty){chosen=unvisited[random.nextInt(unvisited.length)];}
      else{
        double best=double.negativeInfinity;chosen=choices.keys.first;
        for(final k in choices.keys){
          final a=node[k]!;
          final score=sign*a.total/a.visits+1.35*sqrt(log(max(1,a.available))/a.visits);
          if(score>best){best=score;chosen=k;}
        }
      }
      final arm=node[chosen]!;
      path.add(arm);nodes++;
      g.applyLegal(choices[chosen]!);
      if(arm.visits==0){
        // Rollout from expansion, without storing hidden states.
        for(int j=ply+1;j<max(8,r.depth*3)&&g.winner<0;j++){
          final legal=g.legal();if(legal.isEmpty)break;
          g.applyLegal(legal[random.nextInt(legal.length)]);nodes++;
          if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
        }
        break;
      }
      if((r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))break;
    }
    final PositionScore score=r.model?.score??heuristicScore;
    double value;
    try{
      if(r.quiescence){
        value=_quiesce(g,r.player,score,double.negativeInfinity,double.infinity,(){
          nodes++;
          if(nodes>1000000||(r.millis!=null&&watch.elapsedMilliseconds>=r.millis!))throw _Timeout();
        },()=>qNodes++);
      }else{value=score(g,r.player);}
    }on _Timeout{break;}
    for(final a in path){a.visits++;a.total+=value;}
    iterations++;
  }
  final root=iterations==0?null:tree[rootKey];
  Move best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final arm=root?[rootMoveKeys[m]];
    if(arm!=null&&arm.visits>0&&arm.visits>count){count=arm.visits;best=m;value=arm.total/max(1,arm.visits);}
  }
  return SearchResult(best,value,nodes,iterations,r.quiescence?'ISMCTS + Q':'ISMCTS expérimental',quiescenceNodes:qNodes);
}
