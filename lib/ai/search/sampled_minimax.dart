part of '../search.dart';

/// Independent deterministic worlds have independent transposition tables.
class _SampleTree{
  final int player;
  final PositionScore score;
  final void Function() tick;
  final table=<String,_Entry>{};
  final history=<Move,int>{};
  final bool quiescence;
  int qNodes=0;
  _SampleTree(this.player,this.score,this.tick,this.quiescence);
  double look(Game g,int left,double alpha,double beta){
    if(left<=0&&quiescence)return _quiesce(g,player,score,alpha,beta,tick,()=>qNodes++);
    tick();
    if(left<=0||g.winner>=0)return score(g,player);
    final moves=g.legal();if(moves.isEmpty)return score(g,player);
    // Exact state, including turn and RNG; do not merge distinct hidden worlds.
    final key=left>=2?g.key:null;
    final entry=key==null?null:table[key];
    final a0=alpha,b0=beta;
    if(entry!=null&&entry.depth==left){
      if(entry.flag==0)return entry.score;
      if(entry.flag==1)alpha=max(alpha,entry.score);
      if(entry.flag==2)beta=min(beta,entry.score);
      if(alpha>=beta)return entry.score;
    }
    if(moves.length>1){
      int rank(Move m){
        if(m==entry?.best)return 100000000;
        return (history[m]??0)+(switch(m.kind){
          'mindbug'||'action'||'hunt'||'destroy_target'||'control'=>12,
          'attack'||'block'||'play'=>6,
          _=>0,
        });
      }
      // Avoid repeated comparator-side scoring.
      final ranked=[for(int i=0;i<moves.length;i++)(move:moves[i],rank:rank(moves[i]),order:i)];
      ranked.sort((a,b){final cmp=b.rank.compareTo(a.rank);return cmp==0?a.order.compareTo(b.order):cmp;});
      for(int i=0;i<moves.length;i++){moves[i]=ranked[i].move;}
    }
    final maximizing=g.actor==player;
    double v=maximizing?double.negativeInfinity:double.infinity;
    Move? best;
    for(final m in moves){
      final next=look(g.afterLegal(m),left-1,alpha,beta);
      if(best==null||(maximizing?next>v:next<v)){v=next;best=m;}
      if(maximizing){alpha=max(alpha,v);}else{beta=min(beta,v);}
      if(alpha>=beta){
        if(history.length<4096)history.update(m,(x)=>min(100000,x+left*left),ifAbsent:()=>left*left);
        break;
      }
    }
    if(key!=null&&table.length<12000&&(entry==null||entry.depth<=left)){
      table[key]=_Entry(left,v,v<=a0?2:v>=b0?1:0,best);
    }
    return v;
  }
}
/// Iterative search in sampled worlds. Root pruning uses the maximum possible
/// score (+1) of each unevaluated world, so no promising root is discarded.
/// All scores passed to this function must be in [-1,1].
/// Direct callers in the historical training/benchmark lab retain the legacy
/// horizon by default; live SearchRequest explicitly enables quiescence.
SearchResult sampledDecision(GameObservation obs,int player,int depth,Random rng,PositionScore score,
    {int worlds=2,int? millis,bool iterative=false,bool quiescence=false}){
  final roots=obs.legal;
  if(roots.isEmpty)throw StateError('No legal action');
  if(roots.length==1)return SearchResult(roots.single,0,0,0,'Forced');
  final watch=Stopwatch()..start();
  final samples=List.generate(worlds,(_)=>obs.sample(rng));
  int nodes=0,completed=0;
  void tick(){
    nodes++;
    // A monotonic clock check every 32 nodes reduces hot-loop overhead.
    if(nodes>1000000||(millis!=null&&(nodes==1||(nodes&31)==0)&&watch.elapsedMilliseconds>=millis))throw _Timeout();
  }
  final trees=List.generate(worlds,(_)=>_SampleTree(player,score,tick,quiescence));
  // Root successors are immutable to the search; build only once per world.
  final children=[for(final world in samples)[for(final root in roots)world.afterLegal(root)]];
  var order=List.generate(roots.length,(i)=>i);
  int bestIndex=0;double value=0;
  for(int d=iterative?1:depth;d<=depth;d++){
    final sums=List<double>.filled(roots.length,double.negativeInfinity);
    try{
      double bestSum=double.negativeInfinity;int candidate=order.first;
      for(final i in order){
        double sum=0;bool rejected=false;
        for(int w=0;w<worlds;w++){
          final remaining=worlds-w-1;
          // Strict inequality protects original root-order tie breaking.
          final bound=bestSum-sum-remaining-1e-12;
          final v=trees[w].look(children[w][i],d-1,bound,double.infinity);
          sum+=v;
          if(sum+remaining<bestSum-1e-12){rejected=true;break;}
        }
        if(rejected)continue;
        sums[i]=sum;
        if(sum>bestSum||(sum==bestSum&&i<candidate)){bestSum=sum;candidate=i;}
      }
      bestIndex=candidate;value=bestSum/worlds;completed=d;
      order.sort((a,b){final c=sums[b].compareTo(sums[a]);return c==0?a.compareTo(b):c;});
    }on _Timeout{break;}
  }
  return SearchResult(roots[bestIndex],value,nodes,completed,quiescence?'Sampled minimax + Q':depth==1?'Greedy (sampled)':'Sampled minimax',quiescenceNodes:trees.fold<int>(0,(n,t)=>n+t.qNodes));
}
