import 'package:flutter/material.dart';
import '../../ai/neural_model.dart';
import '../../ai/search.dart';
import '../../data/app_language.dart';
import '../../engine/game_engine.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/theme/app_theme.dart';
import '../battle/adaptive_board.dart';

/// Only the player's original information set is retained for review.
class ReviewDecision {
  final GameObservation observation;
  final int turn;
  final Move chosen;
  final Map<Move,String> labels;
  final List<CardViewData> own,enemy,hand,discard;
  final CardViewData? pending;
  final int ownHp,enemyHp,ownBugs,enemyBugs,ownDeck,enemyDeck,enemyHand,ownDiscard,enemyDiscard;
  PositionAnalysis? analysis;
  ReviewDecision(Game g,this.chosen,{this.analysis}):
    observation=GameObservation.fromGame(g,0),turn=g.turn,
    labels={for(final m in g.legal())m:g.label(m)},
    own=[for(final c in g.sides[0].board)g.view(c,controller:0)],
    enemy=[for(final c in g.sides[1].board)g.view(c,controller:1)],
    hand=[for(final c in g.sides[0].hand)g.view(c)],
    discard=[for(final side in g.sides)for(final c in side.discard)
      if(g.legal().any((m)=>m.a==c.uid||m.b==c.uid))g.view(c)],
    pending=g.pending==null?null:g.view(g.pending!),
    ownHp=g.sides[0].hp,enemyHp=g.sides[1].hp,ownBugs=g.sides[0].bugs,enemyBugs=g.sides[1].bugs,
    ownDeck=g.sides[0].deck.length,enemyDeck=g.sides[1].deck.length,enemyHand=g.sides[1].hand.length,
    ownDiscard=g.sides[0].discard.length,enemyDiscard=g.sides[1].discard.length;
  double? get loss{
    final a=analysis,c=a?.forMove(chosen);
    return a==null||c==null?null:(a.best.percent-c.percent).clamp(0,100).toDouble();
  }
}
String estimateText(ActionEstimate a)=>'${a.percent.toStringAsFixed(0)} %';
String estimateDelta(double points)=>'${points>=0?"+":""}${points.toStringAsFixed(1)}';
Color estimateColor(double loss)=>loss<3?AppTheme.accent:loss<10?const Color(0xFFEFB95E):const Color(0xFFE68585);

class ReviewPage extends StatefulWidget {
  final List<ReviewDecision> decisions;
  final NeuralModel? model;
  final int winner,depth,millis;
  const ReviewPage({super.key,required this.decisions,required this.model,required this.winner,this.depth=4,this.millis=1000});
  @override State<ReviewPage> createState()=>_ReviewPageState();
}
class _ReviewPageState extends State<ReviewPage>{
  AnalysisJob? job;
  bool running=false;
  String? error;
  int ticket=0;
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_)=>_run());}
  @override void dispose(){ticket++;job?.cancel();super.dispose();}
  void _stop(){ticket++;job?.cancel();job=null;setState(()=>running=false);}
  Future<void> _run()async{
    if(!mounted||running)return;
    final id=++ticket;
    setState((){running=true;error=null;});
    try{
      for(int i=0;i<widget.decisions.length;i++){
        final d=widget.decisions[i];
        if(d.analysis!=null)continue;
        final worker=AnalysisJob();job=worker;
        final a=await worker.run(AnalysisRequest(d.observation,model:widget.model,
          depth:widget.depth,millis:widget.millis,seed:i+17031));
        if(!mounted||id!=ticket)return;
        setState(()=>d.analysis=a);
      }
    }catch(e){if(mounted&&id==ticket)setState(()=>error='$e');}
    finally{if(mounted&&id==ticket)setState((){running=false;job=null;});}
  }
  @override Widget build(BuildContext context){
    final done=widget.decisions.where((d)=>d.loss!=null).toList();
    final sorted=List<ReviewDecision>.of(done)..sort((a,b)=>b.loss!.compareTo(a.loss!));
    final mean=done.isEmpty?0.0:done.fold<double>(0,(n,d)=>n+d.loss!)/done.length;
    return Scaffold(appBar:AppBar(title:Text(tr('Revue de partie','Game review'))),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text(widget.winner==0?tr('Victoire','Victory'):widget.winner==2?tr('Égalité','Draw'):tr('Défaite','Defeat'),
          style:Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height:8),
        Text(tr('${done.length}/${widget.decisions.length} décisions analysées','${done.length}/${widget.decisions.length} decisions analyzed')),
        if(running)LinearProgressIndicator(value:widget.decisions.isEmpty?1:done.length/widget.decisions.length),
        if(done.isNotEmpty)...[
          const SizedBox(height:12),
          Text(tr('Écart moyen : ${mean.toStringAsFixed(1)} pts','Average loss: ${mean.toStringAsFixed(1)} pts'),style:Theme.of(context).textTheme.titleLarge),
          Text(tr('${done.where((d)=>d.loss!<3).length} décisions proches du meilleur coup','${done.where((d)=>d.loss!<3).length} decisions close to the best move')),
        ],
        const SizedBox(height:8),
        Text(widget.model==null?tr('Indice heuristique (0–100), pas une probabilité.','Heuristic index (0–100), not a probability.'):
          tr('Chances de victoire estimées, non garanties. Informations cachées échantillonnées.','Estimated win chances, not guaranteed. Hidden information sampled.'),
          style:Theme.of(context).textTheme.bodySmall),
        if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
        if(running)OutlinedButton(onPressed:_stop,child:Text(tr('Suspendre','Pause')))
        else if(done.length<widget.decisions.length)OutlinedButton(onPressed:_run,child:Text(tr('Reprendre','Resume'))),
        if(sorted.isNotEmpty)...[
          const SizedBox(height:16),Text(tr('À revoir en priorité','Review first'),style:Theme.of(context).textTheme.titleMedium),
          for(final d in sorted.where((d)=>d.loss!>=3).take(5))decisionTile(d),
          const SizedBox(height:16),Text(tr('Toutes les décisions','All decisions'),style:Theme.of(context).textTheme.titleMedium),
        ],
        for(final d in widget.decisions)decisionTile(d),
        if(widget.decisions.isEmpty)Text(tr('Aucun choix non forcé à analyser.','No non-forced decisions to analyze.')),
      ])));
  }
  Widget decisionTile(ReviewDecision d)=>ListTile(
    contentPadding:EdgeInsets.zero,
    title:Text('T${d.turn} · ${d.labels[d.chosen]}',maxLines:2,overflow:TextOverflow.ellipsis),
    subtitle:d.analysis==null?Text(tr('En attente','Pending')):Text(tr('Meilleur : ${d.labels[d.analysis!.best.move]}','Best: ${d.labels[d.analysis!.best.move]}'),maxLines:2,overflow:TextOverflow.ellipsis),
    trailing:d.loss==null?null:Text('-${d.loss!.toStringAsFixed(1)} pts',style:TextStyle(color:estimateColor(d.loss!),fontWeight:FontWeight.w700)),
    onTap:d.analysis==null?null:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>ReviewPositionPage(decision:d))));
}
class ReviewPositionPage extends StatelessWidget{
  final ReviewDecision decision;
  const ReviewPositionPage({super.key,required this.decision});
  @override Widget build(BuildContext context){
    final d=decision,a=d.analysis!;
    return Scaffold(appBar:AppBar(title:Text(tr('Tour ${d.turn}','Turn ${d.turn}'))),body:SafeArea(child:Column(children:[
      Expanded(flex:3,child:AdaptiveBattleBoard(enemy:d.enemy,own:d.own,hand:d.hand,
        enemyHp:d.enemyHp,ownHp:d.ownHp,enemyBugs:d.enemyBugs,ownBugs:d.ownBugs,
        enemyHand:d.enemyHand,enemyDeck:d.enemyDeck,ownDeck:d.ownDeck,
        enemyDiscard:d.enemyDiscard,ownDiscard:d.ownDiscard,enemyName:'IA',ownName:tr('Toi','You'),
        status:tr('Avant la décision','Before the decision'),pending:d.pending,discardOptions:d.discard,
        selectedIds:{if(d.chosen.a.isNotEmpty)d.chosen.a,if(d.chosen.b.isNotEmpty)d.chosen.b},
        targets:{if(a.best.move.a.isNotEmpty)a.best.move.a,if(a.best.move.b.isNotEmpty)a.best.move.b})),
      const Divider(height:1),
      Padding(padding:const EdgeInsets.all(8),child:Text(tr('P${a.depth} · ${a.worlds} scénarios · ${a.elapsedMs} ms','D${a.depth} · ${a.worlds} worlds · ${a.elapsedMs} ms'))),
      Expanded(flex:2,child:ListView(children:[for(final e in a.actions)ListTile(
        dense:true,title:Text(d.labels[e.move]??e.move.kind),
        subtitle:Text(e.move==d.chosen?tr('Coup joué','Played'):e.move==a.best.move?tr('Meilleur coup','Best move'):'-${(a.best.percent-e.percent).toStringAsFixed(1)} pts'),
        trailing:Text(a.neural?estimateText(e):'${e.percent.toStringAsFixed(0)}/100',style:TextStyle(color:estimateColor(a.best.percent-e.percent),fontWeight:FontWeight.bold)),
        selected:e.move==d.chosen,
      )])),
    ])));
  }
}
