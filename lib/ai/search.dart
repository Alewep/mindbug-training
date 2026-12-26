import 'dart:isolate';
import 'dart:math';
import '../engine/game_engine.dart';
import '../shared/cards/card_view_data.dart';
import 'neural_model.dart';

enum AiMode { local, minimax, hidden, sampled, random }
class SearchRequest {
  final Game? full;
  final GameObservation? observation;
  final int player, depth, millis, seed;
  final NeuralModel? model;
  final bool sampled;
  SearchRequest.full(this.full,{required this.player,required this.depth,required this.millis,this.seed=0,this.model}):observation=null,sampled=false;
  SearchRequest.hidden(this.observation,{required this.player,required this.depth,required this.millis,this.seed=0,this.model,this.sampled=false}):full=null;
}
class SearchResult {
  final Move move;
  final double score;
  final int nodes,depth;
  final String method;
  const SearchResult(this.move,this.score,this.nodes,this.depth,this.method);
}

double evaluate(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?100000:-100000;
  double value(int i){
    final s=g.sides[i];
    double v=s.hp*12.0+s.bugs*6.0+s.hand.length*1.7+s.deck.length*.65;
    for(final c in s.board){
      v+=3+g.power(c,i)*.65+c.tokens*.65;
      if(g.has(c,i,CardKeyword.frenzy))v+=3;
      if(g.has(c,i,CardKeyword.poisonous))v+=2.5;
      if(g.has(c,i,CardKeyword.sneaky))v+=2.8;
      if(g.has(c,i,CardKeyword.hunter))v+=1.1;
      if(g.has(c,i,CardKeyword.tough)&&!c.spent)v+=2.6;
    }
    return v;
  }
  return value(p)-value(1-p);
}
class _Timeout implements Exception{}
class _Entry{
  final int depth,flag;
  final double score;
  final Move? best;
  const _Entry(this.depth,this.score,this.flag,this.best);
}
class _Minimax {
  final int player,budget;
  final NeuralModel? model;
  double score(Game g)=>g.winner>=0||model==null?evaluate(g,player):1000*model!.score(g,player);
  final Stopwatch watch=Stopwatch()..start();
  final Map<String,_Entry> table={};
  int nodes=0;
  _Minimax(this.player,this.budget,this.model);
  void tick(){
    nodes++;
    if(nodes>150000||watch.elapsedMilliseconds>=budget)throw _Timeout();
  }
  List<Move> ordered(Game g,Move? preferred){
    final moves=g.legal().toList();
    double rank(Move m){
      if(m==preferred)return 100000;
      if(m.kind=='mindbug'||m.kind=='action')return 20;
      final c=g.card(m.a);
      if(m.kind=='attack'||m.kind=='play'||m.kind=='block')return 5+(c?.def.power??0).toDouble();
      return 0;
    }
    moves.sort((a,b)=>rank(b).compareTo(rank(a)));return moves;
  }
  double search(Game g,int depth,double alpha,double beta){
    tick();
    if(depth<=0||g.winner>=0)return score(g);
    final key=g.key, entry=table[key],a0=alpha,b0=beta;
    if(entry!=null&&entry.depth>=depth){
      if(entry.flag==0)return entry.score;
      if(entry.flag==1)alpha=max(alpha,entry.score);
      if(entry.flag==2)beta=min(beta,entry.score);
      if(alpha>=beta)return entry.score;
    }
    final maximizing=g.actor==player;
    double best=maximizing?double.negativeInfinity:double.infinity;
    Move? bestMove;
    for(final m in ordered(g,entry?.best)){
      final v=search(g.after(m),depth-1,alpha,beta);
      if((maximizing&&v>best)||(!maximizing&&v<best)){best=v;bestMove=m;}
      if(maximizing){alpha=max(alpha,best);}else{beta=min(beta,best);}
      if(alpha>=beta)break;
    }
    if(bestMove==null)return score(g);
    if(table.length<40000)table[key]=_Entry(depth,best,best<=a0?2:best>=b0?1:0,bestMove);
    return best;
  }
  SearchResult run(Game g,int maxDepth){
    final moves=g.legal();
    if(moves.isEmpty)throw StateError('No legal action');
    Move best=moves.first;
    double bestScore=score(g);int completed=0;
    for(int d=1;d<=maxDepth;d++){
      try{
        double candidateScore=double.negativeInfinity;Move candidate=best;
        for(final m in ordered(g,best)){
          final v=search(g.after(m),d-1,candidateScore,double.infinity);
          if(v>candidateScore){candidateScore=v;candidate=m;}
        }
        best=candidate;bestScore=candidateScore;completed=d;
        if(bestScore.abs()>=100000)break;
      }on _Timeout{break;}
    }
    return SearchResult(best,bestScore,nodes,completed,'Minimax αβ');
  }
}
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
  int iterations=0,nodes=0;
  String? rootKey;
  final rootMoveKeys=<Move,String>{};
  while(iterations<600&&watch.elapsedMilliseconds<r.millis){
    var g=obs.sample(random);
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
      g=g.after(choices[chosen]!);
      if(arm.visits==0){
        // Rollout from expansion, without storing hidden states.
        for(int j=ply+1;j<max(8,r.depth*3)&&g.winner<0;j++){
          final legal=g.legal();if(legal.isEmpty)break;
          g=g.after(legal[random.nextInt(legal.length)]);nodes++;
          if(watch.elapsedMilliseconds>=r.millis)break;
        }
        break;
      }
      if(watch.elapsedMilliseconds>=r.millis)break;
    }
    final value=r.model?.score(g,r.player)??heuristicScore(g,r.player);
    for(final a in path){a.visits++;a.total+=value;}
    iterations++;
  }
  final root=tree[rootKey];
  Move best=roots.first;int count=-1;double value=0;
  for(final m in roots){
    final arm=root?[rootMoveKeys[m]];
    if(arm!=null&&arm.visits>count){count=arm.visits;best=m;value=arm.total/max(1,arm.visits);}
  }
  return SearchResult(best,value,nodes,iterations,'ISMCTS expérimental');
}
typedef PositionScore=double Function(Game,int);
double heuristicScore(Game g,int p){
  if(g.winner>=0)return g.winner==2?0:g.winner==p?1:-1;
  return (evaluate(g,p)/65).clamp(-.99,.99).toDouble();
}
/// Identical sampled-world search in the app and tournament. Depth 1 evaluates
/// each legal action's immediate successor; higher depth explores replies.
SearchResult sampledDecision(GameObservation obs,int player,int depth,Random rng,PositionScore score,
    {int worlds=2,int? millis,bool iterative=false}){
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  if(roots.length==1)return SearchResult(roots.single,0,0,0,'Forced');
  final watch=Stopwatch()..start();
  final samples=List.generate(worlds,(_)=>obs.sample(rng));
  int nodes=0,completed=0;
  Move best=roots.first;double value=0;
  double look(Game g,int left,double alpha,double beta){
    nodes++;
    if(millis!=null&&(nodes>150000||watch.elapsedMilliseconds>=millis))throw _Timeout();
    if(left<=0||g.winner>=0)return score(g,player);
    final moves=g.legal();if(moves.isEmpty)return score(g,player);
    final maximizing=g.actor==player;
    double v=maximizing?double.negativeInfinity:double.infinity;
    for(final m in moves){
      final next=look(g.after(m),left-1,alpha,beta);
      if(maximizing){v=max(v,next);alpha=max(alpha,v);}else{v=min(v,next);beta=min(beta,v);}
      if(alpha>=beta)break;
    }
    return v;
  }
  for(int d=iterative?1:depth;d<=depth;d++){
    final sums=List<double>.filled(roots.length,0);
    try{
      for(final world in samples){
        for(int i=0;i<roots.length;i++){
          sums[i]+=look(world.after(roots[i]),d-1,double.negativeInfinity,double.infinity);
        }
      }
      int index=0;
      for(int i=1;i<sums.length;i++){if(sums[i]>sums[index])index=i;}
      best=roots[index];value=sums[index]/worlds;completed=d;
    }on _Timeout{break;}
  }
  return SearchResult(best,value,nodes,completed,depth==1?'Greedy (sampled)':'Sampled minimax');
}
SearchResult search(SearchRequest request){
  final model=request.model;
  if(model!=null){
    final g=request.full??request.observation!.sample(Random(request.seed));
    if(!model.compatibleGame(g))throw StateError('Neural model incompatible with rotation');
  }
  if(request.full!=null){
    return _Minimax(request.player,request.millis,model).run(request.full!,request.depth);
  }
  if(request.sampled||request.depth==1){
    return sampledDecision(request.observation!,request.player,request.depth,Random(request.seed),
      model?.score??heuristicScore,millis:request.millis,iterative:true);
  }
  return hiddenSearch(request);
}

void _worker((SendPort,SearchRequest) input){
  try{input.$1.send(search(input.$2));}
  catch(e){input.$1.send('Erreur moteur : $e');}
}
/// Kill the worker on cancellation, not just its UI callback.
class SearchJob{
  final ReceivePort _port=ReceivePort();
  Isolate? _isolate;
  bool _cancelled=false;
  Future<SearchResult?> run(SearchRequest request) async{
    final result=_port.first;
    try{
      _isolate=await Isolate.spawn(_worker,(_port.sendPort,request));
      if(_cancelled){_isolate?.kill(priority:Isolate.immediate);return null;}
      final value=await result;
      if(_cancelled)return null;
      if(value is SearchResult)return value;
      throw StateError(value.toString());
    }finally{_isolate?.kill();_port.close();}
  }
  void cancel(){_cancelled=true;_isolate?.kill(priority:Isolate.immediate);_port.close();}
}
