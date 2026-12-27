import 'package:flutter/material.dart';
import '../../ai/neural_model.dart';
import '../../ai/search.dart';
import '../../data/app_language.dart';
import '../../engine/game_engine.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/theme/app_theme.dart';
import '../battle/adaptive_board.dart';
import 'move_quality.dart';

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
  MoveQuality? get quality=>classifyMove(analysis,chosen);
  double? get loss{
    final a=analysis,c=a?.forMove(chosen);
    return a==null||c==null?null:(a.best.percent-c.percent).clamp(0,100).toDouble();
  }
}
String estimateText(ActionEstimate a)=>'${a.percent.toStringAsFixed(0)} %';
String estimateDelta(double points)=>'${points>=0?"+":""}${points.toStringAsFixed(1)}';
Color estimateColor(double loss)=>loss<3?AppTheme.accent:loss<10?const Color(0xFFEFB95E):const Color(0xFFE68585);

String qualityLabel(MoveQuality q)=>switch(q){
  MoveQuality.brilliant=>tr('Brillant','Brilliant'),
  MoveQuality.best=>tr('Meilleur','Best'),
  MoveQuality.good=>tr('Bon coup','Good'),
  MoveQuality.mistake=>tr('Erreur','Mistake'),
  MoveQuality.blunder=>tr('Gaffe','Blunder'),
};
String qualitySymbol(MoveQuality q)=>switch(q){
  MoveQuality.brilliant=>'!!',MoveQuality.best=>'★',MoveQuality.good=>'✓',
  MoveQuality.mistake=>'?',MoveQuality.blunder=>'??',
};
String qualityHint(MoveQuality q)=>switch(q){
  MoveQuality.brilliant=>tr('Découverte tactique à profondeur ≥ 3 : nettement meilleure qu’à P1 et que les autres actions.','Tactical discovery at depth ≥ 3: substantially better than at D1 and than the alternatives.'),
  MoveQuality.best=>tr('Écart au meilleur coup ≤ 0,5 point.','At most 0.5 points below the best move.'),
  MoveQuality.good=>tr('Écart supérieur à 0,5 et inférieur à 5 points.','More than 0.5 and less than 5 points below the best move.'),
  MoveQuality.mistake=>tr('Écart de 5 à moins de 20 points.','Between 5 and less than 20 points below the best move.'),
  MoveQuality.blunder=>tr('Écart d’au moins 20 points.','At least 20 points below the best move.'),
};
Color qualityColor(MoveQuality q)=>switch(q){
  MoveQuality.brilliant=>const Color(0xFF73D4D0),
  MoveQuality.best=>AppTheme.accent,
  MoveQuality.good=>const Color(0xFF96BA95),
  MoveQuality.mistake=>const Color(0xFFEFB95E),
  MoveQuality.blunder=>const Color(0xFFE68585),
};
class QualityMark extends StatelessWidget{
  final MoveQuality quality;
  const QualityMark(this.quality,{super.key});
  @override Widget build(BuildContext context)=>Tooltip(message:'${qualityLabel(quality)} · ${qualityHint(quality)}',child:Container(
    width:30,height:30,alignment:Alignment.center,
    decoration:BoxDecoration(color:qualityColor(quality).withValues(alpha:.18),borderRadius:BorderRadius.circular(8)),
    child:Text(qualitySymbol(quality),style:TextStyle(color:qualityColor(quality),fontSize:18,fontWeight:FontWeight.w800))));
}
class ReviewPage extends StatefulWidget {
  final List<ReviewDecision> decisions;
  final NeuralModel? model;
  final int winner,depth;
  final int? millis;
  final bool quiescence;
  const ReviewPage({super.key,required this.decisions,required this.model,required this.winner,this.depth=4,this.millis=1000,this.quiescence=true});
  @override State<ReviewPage> createState()=>_ReviewPageState();
}
class _ReviewPageState extends State<ReviewPage>{
  AnalysisJob? job;
  bool running=false,showBest=false;
  String? error;
  int ticket=0;
  int? cursor;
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
          depth:widget.depth,millis:widget.millis,seed:i+17031,quiescence:widget.quiescence));
        if(!mounted||id!=ticket)return;
        setState(()=>d.analysis=a);
      }
    }catch(e){if(mounted&&id==ticket)setState(()=>error='$e');}
    finally{if(mounted&&id==ticket)setState((){running=false;job=null;});}
  }
  void go(int index)=>setState((){cursor=index.clamp(0,widget.decisions.length-1).toInt();showBest=false;});
  void summary()=>setState((){cursor=null;showBest=false;});
  String value(PositionAnalysis a,double percent)=>a.neural?'${percent.toStringAsFixed(0)} %':'${percent.toStringAsFixed(0)}/100';
  @override Widget build(BuildContext context){
    final done=widget.decisions.where((d)=>d.loss!=null).toList();
    final index=cursor;
    if(index!=null)return PopScope(canPop:false,onPopInvokedWithResult:(didPop,_) {if(!didPop)summary();},child:step(index,done.length));
    final mean=done.isEmpty?0.0:done.fold<double>(0,(n,d)=>n+d.loss!)/done.length;
    return Scaffold(appBar:AppBar(title:Text(tr('Revue de partie','Game review'))),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text(widget.winner==0?tr('Victoire','Victory'):widget.winner==2?tr('Égalité','Draw'):tr('Défaite','Defeat'),
          style:Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height:8),
        Text(tr('${done.length}/${widget.decisions.length} décisions analysées','${done.length}/${widget.decisions.length} decisions analyzed')),
        if(running)LinearProgressIndicator(value:widget.decisions.isEmpty?1:done.length/widget.decisions.length),
        if(done.isNotEmpty)...[
          const SizedBox(height:16),
          Row(children:[for(final q in MoveQuality.values)Expanded(child:Column(children:[
            QualityMark(q),const SizedBox(height:4),
            Text('${done.where((d)=>d.quality==q).length}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18)),
            Text(qualityLabel(q),style:const TextStyle(fontSize:10),textAlign:TextAlign.center,maxLines:1),
          ]))]),
          const SizedBox(height:12),
          Text(tr('Écart moyen : ${mean.toStringAsFixed(1)} pts','Average loss: ${mean.toStringAsFixed(1)} pts')),
        ],
        const SizedBox(height:12),
        Text(widget.model==null?tr('Indice heuristique (0–100), pas une probabilité.','Heuristic index (0–100), not a probability.'):
          tr('Estimations sur les informations disponibles au moment du coup.','Estimates using information available when the move was played.'),
          style:Theme.of(context).textTheme.bodySmall),
        if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
        if(widget.decisions.isNotEmpty)...[
          const SizedBox(height:12),
          FilledButton(key:const ValueKey('start-review'),onPressed:()=>go(0),child:Text(tr('Commencer la revue','Start review'))),
          if(running)OutlinedButton(onPressed:_stop,child:Text(tr('Suspendre le calcul','Pause analysis')))
          else if(done.length<widget.decisions.length)OutlinedButton(onPressed:_run,child:Text(tr('Reprendre le calcul','Resume analysis'))),
          const SizedBox(height:12),
          Text(tr('Tes décisions','Your decisions'),style:Theme.of(context).textTheme.titleMedium),
          for(int i=0;i<widget.decisions.length;i++)decisionTile(i),
        ]else Text(tr('Aucun choix non forcé à analyser.','No non-forced decisions to analyze.')),
      ])));
  }
  Widget decisionTile(int index){
    final d=widget.decisions[index],q=d.quality;
    return ListTile(key:ValueKey('review-decision-$index'),contentPadding:EdgeInsets.zero,
      leading:q==null?const Icon(Icons.more_horiz):QualityMark(q),
      title:Text('T${d.turn} · ${d.labels[d.chosen]}',maxLines:2,overflow:TextOverflow.ellipsis),
      subtitle:Text(q==null?tr('En attente','Pending'):qualityLabel(q)),
      trailing:d.loss==null?const Icon(Icons.chevron_right):Text('-${d.loss!.toStringAsFixed(1)} pts',style:TextStyle(color:q==null?AppTheme.muted:qualityColor(q),fontWeight:FontWeight.w700)),
      onTap:()=>go(index));
  }
  Widget step(int index,int analyzed){
    final d=widget.decisions[index],a=d.analysis,q=d.quality,played=a?.forMove(d.chosen);
    final shown=showBest&&a!=null?a.best.move:d.chosen;
    final ids={if(shown.a.isNotEmpty)shown.a,if(shown.b.isNotEmpty)shown.b};
    final alternative=a!=null&&a.best.move!=d.chosen;
    return Scaffold(appBar:AppBar(
      leading:IconButton(tooltip:tr('Résumé','Summary'),onPressed:summary,icon:const Icon(Icons.arrow_back)),
      title:Text(tr('Tour ${d.turn}','Turn ${d.turn}')),
      actions:[IconButton(tooltip:tr('Liste des décisions','Decision list'),onPressed:summary,icon:const Icon(Icons.list))]),
      body:SafeArea(child:Column(children:[
        Expanded(flex:5,child:AdaptiveBattleBoard(key:ValueKey('review-board-$index'),enemy:d.enemy,own:d.own,hand:d.hand,
          enemyHp:d.enemyHp,ownHp:d.ownHp,enemyBugs:d.enemyBugs,ownBugs:d.ownBugs,
          enemyHand:d.enemyHand,enemyDeck:d.enemyDeck,ownDeck:d.ownDeck,
          enemyDiscard:d.enemyDiscard,ownDiscard:d.ownDiscard,enemyName:'IA',ownName:tr('Toi','You'),
          status:showBest?tr('Meilleur coup','Best move'):tr('Avant la décision','Before the decision'),
          pending:d.pending,discardOptions:d.discard,selectedIds:ids)),
        const Divider(height:1),
        Expanded(flex:3,child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(12,8,12,8),child:Column(
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Row(children:[
              if(q!=null)QualityMark(q)else const Icon(Icons.more_horiz),
              const SizedBox(width:8),
              Expanded(child:Text(q==null?tr('Analyse en attente','Analysis pending'):qualityLabel(q),
                style:TextStyle(fontSize:18,fontWeight:FontWeight.w800,color:q==null?null:qualityColor(q)))),
              if(d.loss!=null)Text('-${d.loss!.toStringAsFixed(1)} pts',style:TextStyle(color:q==null?AppTheme.muted:qualityColor(q),fontWeight:FontWeight.bold)),
            ]),
            const SizedBox(height:8),
            comparison(tr('Coup joué','Played'),d.labels[d.chosen]??d.chosen.kind,played==null||a==null?null:value(a,played.percent)),
            if(a!=null)...[
              const SizedBox(height:5),
              comparison(tr('Meilleur coup','Best move'),d.labels[a.best.move]??a.best.move.kind,value(a,a.best.percent)),
              const SizedBox(height:8),
              Row(children:[
                if(alternative)Expanded(child:OutlinedButton(key:const ValueKey('review-show-best'),onPressed:()=>setState(()=>showBest=!showBest),
                  child:Text(showBest?tr('Coup joué','Played move'):tr('Voir le meilleur','Show best'),maxLines:1,overflow:TextOverflow.ellipsis))),
                if(alternative)const SizedBox(width:6),
                Expanded(child:OutlinedButton(key:const ValueKey('review-alternatives'),onPressed:()=>alternatives(d,a),
                  child:Text(tr('Alternatives','Alternatives')))),
              ]),
              Text(tr('P${a.depth}${widget.quiescence?"+Q":""} · ${a.worlds} scénarios · ${a.neural?"Victoire estimée":"Indice heuristique"}','D${a.depth}${widget.quiescence?"+Q":""} · ${a.worlds} worlds · ${a.neural?"Estimated win chance":"Heuristic index"}'),
                style:Theme.of(context).textTheme.bodySmall),
              if(q==MoveQuality.brilliant)Text(tr('Une recherche plus profonde révèle un coup nettement supérieur, sous-estimé à P1.','Deeper search reveals a substantially better move underestimated at D1.'),
                style:Theme.of(context).textTheme.bodySmall),
            ]else ...[
              if(running)LinearProgressIndicator(value:analyzed/widget.decisions.length)
              else OutlinedButton(onPressed:_run,child:Text(tr('Analyser','Analyze'))),
              if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
            ],
          ],
        ))),
        const Divider(height:1),
        Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
          IconButton(key:const ValueKey('review-first'),tooltip:tr('Première décision','First decision'),onPressed:index>0?()=>go(0):null,icon:const Icon(Icons.first_page)),
          IconButton(key:const ValueKey('review-prev'),tooltip:tr('Précédent','Previous'),onPressed:index>0?()=>go(index-1):null,icon:const Icon(Icons.chevron_left)),
          Text('${index+1} / ${widget.decisions.length}',style:const TextStyle(fontWeight:FontWeight.bold)),
          IconButton(key:const ValueKey('review-next'),tooltip:tr('Suivant','Next'),onPressed:index+1<widget.decisions.length?()=>go(index+1):null,icon:const Icon(Icons.chevron_right)),
          IconButton(key:const ValueKey('review-last'),tooltip:tr('Dernière décision','Last decision'),onPressed:index+1<widget.decisions.length?()=>go(widget.decisions.length-1):null,icon:const Icon(Icons.last_page)),
        ]),
      ])));
  }
  Widget comparison(String label,String move,String? estimate)=>Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(label,style:const TextStyle(fontSize:11,color:AppTheme.muted)),
      Text(move,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600)),
    ])),
    if(estimate!=null)Text(estimate,style:const TextStyle(fontWeight:FontWeight.bold)),
  ]);
  Future<void> alternatives(ReviewDecision d,PositionAnalysis a)async{
    await showModalBottomSheet<void>(context:context,showDragHandle:true,builder:(context)=>SafeArea(child:ListView(
      padding:const EdgeInsets.all(16),children:[
        Text(tr('Actions possibles','Legal actions'),style:Theme.of(context).textTheme.titleLarge),
        for(final e in a.actions)ListTile(contentPadding:EdgeInsets.zero,
          leading:e.move==d.chosen?const Icon(Icons.check_circle_outline):null,
          title:Text(d.labels[e.move]??e.move.kind),
          subtitle:Text(e.move==a.best.move?tr('Meilleur coup','Best move'):'-${(a.best.percent-e.percent).toStringAsFixed(1)} pts'),
          trailing:Text(value(a,e.percent),style:TextStyle(color:estimateColor(a.best.percent-e.percent),fontWeight:FontWeight.bold))),
      ])));
  }
}
