import '../../ai/neural_model.dart';
import '../../ai/model_store.dart';
import '../analysis/review_page.dart';
import '../../data/app_language.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../engine/game_engine.dart';
import '../../ai/search.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/theme/app_theme.dart';
import 'adaptive_board.dart';
import 'battle_selection.dart';

class GamePage extends StatefulWidget {
  final Game game;
  final AiMode mode;
  final int depth;
  final int? budgetMs;
  final NeuralModel? model;
  final String modelId;
  final bool coaching,quiescence;
  const GamePage({super.key,required this.game,required this.mode,required this.depth,this.model,this.modelId='heuristic',this.budgetMs,this.coaching=false,this.quiescence=true});
  @override State<GamePage> createState()=>_GamePageState();
}
class _GamePageState extends State<GamePage>{
  late Game game,visible;
  late int displayPlayer;
  SearchJob? job;
  AnalysisJob? adviceJob;
  PositionAnalysis? advice;
  String? adviceError;
  final decisions=<ReviewDecision>[];
  int adviceTicket=0;
  late final NeuralModel? coachModel;
  bool get coaching=>widget.coaching&&!local;
  bool thinking=false,paused=false,resolving=false,sound=true;
  int ticket=0,serial=0;
  final selection=BattleSelection();
  String? error;
  String? get selectedId=>selection.primary;
  BattleEvent? event;
  final random=Random();
  final List<BattleEvent> journal=[];
  static const audio=MethodChannel('mindbug_training/battle_audio');
  bool get local=>widget.mode==AiMode.local;
  bool get aiTurn=>!local&&game.winner<0&&game.actor==1;
  bool get canChoose=>!thinking&&!resolving&&!aiTurn&&game.winner<0;
  String who(int p)=>local?tr('Joueur ${p+1}','Player ${p+1}'):p==0?tr('Toi','You'):tr('IA','AI');
  @override void initState(){
    super.initState();game=widget.game.clone();visible=game;displayPlayer=local?game.actor:0;
    final fallback=ModelStore.instance.models[ModelStore.preferredId]??ModelStore.instance.models['small'];
    coachModel=widget.model??(fallback!=null&&fallback.compatibleGame(game)?fallback:null);
    WidgetsBinding.instance.addPostFrameCallback((_)=>_advance());
  }
  @override void dispose(){ticket++;job?.cancel();_stopAdvice();super.dispose();}
  Future<void> _sound(String kind) async{
    if(!sound)return;
    try{await audio.invokeMethod<void>('play',{'kind':kind});}
    on PlatformException{/* Audio never interrupts the game. */}
    on MissingPluginException{/* Unsupported platform. */}
  }
  Color colorFor(String kind)=>switch(kind){
    'mindbug'=>const Color(0xFFC6A9EC),
    'attack'||'combat'||'damage'||'destroy'=>const Color(0xFFE68585),
    'block'||'shield'=>const Color(0xFF91B7E5),
    'effect'||'token'=>const Color(0xFFEFB95E),
    _=>AppTheme.accent,
  };
  IconData iconFor(String kind)=>switch(kind){
    'mindbug'=>LucideIcons.brain,'attack'||'combat'=>LucideIcons.swords,
    'damage'||'heal'=>LucideIcons.heart,'block'||'shield'=>LucideIcons.shield,
    'destroy'=>LucideIcons.skull,'token'=>LucideIcons.hexagon,
    'effect'=>LucideIcons.zap,'discard'=>LucideIcons.layers,
    'finish'=>LucideIcons.flag,'turn'=>LucideIcons.rotateCcw,_=>LucideIcons.play,
  };
  String readable(String s)=>local?s:s.replaceAll(tr('Joueur 1','Player 1'),tr('Toi','You')).replaceAll(tr('Joueur 2','Player 2'),tr('IA','AI'));
  Future<void> _present(Move m) async{
    if(!mounted||resolving||!game.legal().contains(m))return;
    final frames=<({BattleEvent event,Game state})>[];
    final prior=game;
    final decision=!local&&prior.actor==0&&prior.legal().length>1?ReviewDecision(prior,m,analysis:advice):null;
    _stopAdvice();
    setState((){resolving=true;thinking=false;error=null;selection.clear();});
    try{
      final result=prior.after(m,onEvent:(event,state)=>frames.add((event:event,state:state.clone())));
      if(frames.isEmpty){
        frames.add((event:BattleEvent('turn',prior.label(m),tr('${who(prior.actor)} a pris sa décision.','${who(prior.actor)} made a decision.')),state:result));
      }
      for(final f in frames){
        if(!mounted)return;
        final reduced=MediaQuery.of(context).disableAnimations;
        // Hold the previous public field for a brief destruction fade.
        setState((){
          event=f.event;serial++;
          if(f.event.kind!='destroy'&&f.event.targetPlayer==null)visible=f.state;
          journal.add(f.event);if(journal.length>180)journal.removeAt(0);
        });
        final impact=f.event.kind=='combat'||f.event.targetPlayer!=null;
        if(impact&&!reduced){
          // The hit sound and haptic coincide with contact at 40% of the 560ms animation.
          await Future<void>.delayed(const Duration(milliseconds:224));
          if(!mounted)return;
          if(f.event.targetPlayer!=null)setState(()=>visible=f.state);
          unawaited(_sound(f.event.kind));
          if(sound)unawaited(HapticFeedback.mediumImpact());
          await Future<void>.delayed(const Duration(milliseconds:356));
        }else{
          unawaited(_sound(f.event.kind));
          await Future<void>.delayed(Duration(milliseconds:reduced?80:switch(f.event.kind){
            'turn'=>100,'attack'=>180,'block'=>100,'destroy'=>470,'effect'=>420,'play'||'mindbug'=>280,_=>320,
          }));
        }
        if(!mounted)return;
        setState(()=>visible=f.state);
      }
      setState((){
        game=result;visible=result;event=null;resolving=false;
        if(decision!=null)decisions.add(decision);
        if(local&&result.winner<0)displayPlayer=result.actor;
      });
      _scheduleAdvance();
    }catch(e){
      if(!mounted)return;
      setState((){visible=prior;event=null;resolving=false;error=tr('Résolution impossible : $e','Could not resolve: $e');paused=true;});
    }
  }
  void _scheduleAdvance()=>WidgetsBinding.instance.addPostFrameCallback((_)=>_advance());
  Future<void> _advance() async{
    if(!mounted||thinking||resolving||paused||game.winner>=0)return;
    if(!aiTurn){_requestAdvice();return;}
    if(ModalRoute.of(context)?.isCurrent==false)return;
    final current=++ticket;
    setState((){thinking=true;error=null;});
    if(widget.mode==AiMode.random){
      final moves=game.legal();await _present(moves[random.nextInt(moves.length)]);return;
    }
    final worker=SearchJob();job=worker;
    final duration=widget.budgetMs??switch(widget.depth){1=>350,2=>700,3=>900,5=>1600,_=>2600};
    final request=widget.mode==AiMode.hidden||widget.mode==AiMode.sampled
      ?SearchRequest.hidden(GameObservation.fromGame(game,1),player:1,depth:widget.depth,millis:duration,seed:random.nextInt(1<<30),model:widget.model,sampled:widget.mode==AiMode.sampled,quiescence:widget.quiescence)
      :SearchRequest.full(game.clone(),player:1,depth:widget.depth,millis:duration,model:widget.model,quiescence:widget.quiescence);
    try{
      final watch=Stopwatch()..start();
      final result=await worker.run(request);
      if(!mounted||current!=ticket)return;
      job=null;
      if(result!=null&&game.legal().contains(result.move)){
        final level=widget.mode==AiMode.hidden?tr('${result.depth} simulations','${result.depth} simulations'):tr('Profondeur ${result.depth}/${widget.depth}','Depth ${result.depth}/${widget.depth}');
        journal.add(BattleEvent('effect',tr('Calcul IA','AI search'), '$level · ${result.nodes} n · Q ${result.quiescenceNodes} · ${watch.elapsedMilliseconds} ms'));
        await _present(result.move);
      }
      else{setState((){thinking=false;paused=true;error=tr('Recherche annulée ou action non valide.','Search cancelled or invalid action.');});}
    }catch(e){
      if(!mounted||current!=ticket)return;
      setState((){thinking=false;paused=true;error='$e';job=null;});
    }
  }
  void _stopAdvice(){
    adviceTicket++;adviceJob?.cancel();adviceJob=null;advice=null;adviceError=null;
  }
  Future<void> _requestAdvice()async{
    if(!coaching||!mounted||!canChoose||adviceJob!=null||advice!=null||adviceError!=null)return;
    if(ModalRoute.of(context)?.isCurrent==false)return;
    final worker=AnalysisJob(),id=++adviceTicket;
    setState(()=>adviceJob=worker);
    try{
      final a=await worker.run(AnalysisRequest(GameObservation.fromGame(game,0),
        model:coachModel,depth:widget.mode==AiMode.random?4:widget.depth,millis:widget.mode==AiMode.random?1000:widget.budgetMs??2000,seed:game.turn*8191+decisions.length,quiescence:widget.quiescence));
      if(!mounted||id!=adviceTicket)return;
      setState(()=>advice=a);
    }catch(e){if(mounted&&id==adviceTicket)setState(()=>adviceError=tr('Analyse indisponible','Analysis unavailable'));}
    finally{if(mounted&&id==adviceTicket)setState(()=>adviceJob=null);}
  }
  Map<String,double> get cardAdvice{
    final a=advice;if(!coaching||!canChoose||a==null)return {};
    final result=<String,double>{};
    for(final e in a.actions){
      if(selection.primary!=null&&selection.needsSecond(legal)&&!BattleSelection.ids(e.move).contains(selection.primary))continue;
      for(final id in BattleSelection.ids(e.move)){
        final delta=e.percent-a.baselinePercent;
        if(!result.containsKey(id)||delta>result[id]!)result[id]=delta;
      }
    }
    return result;
  }
  Future<void> _showAdvice()async{
    final a=advice;if(a==null)return;
    final labels={for(final e in a.actions)e.move:game.label(e.move)};
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Scaffold(
      appBar:AppBar(title:Text(tr('Actions possibles','Legal actions'))),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text(a.neural?tr('Victoire estimée : ${a.baselinePercent.toStringAsFixed(0)} %','Estimated win chance: ${a.baselinePercent.toStringAsFixed(0)} %'):
          tr('Indice actuel : ${a.baselinePercent.toStringAsFixed(0)}/100','Current index: ${a.baselinePercent.toStringAsFixed(0)}/100')),
        Text(tr('P${a.depth} + Q · ${a.worlds} scénarios · estimations','D${a.depth} + Q · ${a.worlds} worlds · estimates')),
        const Divider(),
        for(final e in a.actions)ListTile(contentPadding:EdgeInsets.zero,
          title:Text(labels[e.move]??e.move.kind),
          subtitle:Text(tr('Gain : ${estimateDelta(e.percent-a.baselinePercent)} pts','Gain: ${estimateDelta(e.percent-a.baselinePercent)} pts')),
          trailing:Text(a.neural?estimateText(e):'${e.percent.toStringAsFixed(0)}/100',style:TextStyle(color:estimateColor(a.best.percent-e.percent),fontWeight:FontWeight.bold))),
      ])))));
    if(mounted)_scheduleAdvance();
  }
  Future<void> _review()async{
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>ReviewPage(
      decisions:decisions,model:coachModel,winner:game.winner,depth:widget.mode==AiMode.random?4:widget.depth.clamp(1,5).toInt(),
      millis:(widget.budgetMs??2000).clamp(100,2000).toInt(),quiescence:widget.quiescence)));
  }
  void _cancel(){ticket++;job?.cancel();job=null;setState((){thinking=false;paused=true;});}
  String get prompt=>switch(game.phase){
    'garden_discard'=>tr('Choisir une carte à défausser','Choose a card to discard'),
    'reveal_wipe'=>tr('Révéler une carte ou passer','Reveal a card or skip'),
    'copy_play'=>tr('Choisir un effet Jouer à copier','Choose a Play effect to copy'),
    'revive_death'=>tr('Choisir une créature dans une défausse','Choose a creature from a discard pile'),
    'paid_recover'=>tr('Reprendre une carte de votre défausse','Return a card from your discard pile'),
    'death_token_target'=>tr('Choisir un ennemi avec octonite','Choose an enemy with octonite'),
    'marmite_token'=>tr('Placer une octonite','Place one octonite'),
    'discard_control'=>tr('Choisir deux cartes à défausser ou passer','Discard two cards or skip'),
    'control_target'=>tr('Choisir une créature à contrôler','Choose a creature to control'),
    'finished'=>game.winner==2?tr('Égalité','Draw'):local?tr('Joueur ${game.winner+1} gagne','Player ${game.winner+1} wins'):game.winner==0?tr('Victoire !','Victory!'):tr('Défaite','Defeat'),
    'mindbug'=>tr('Mindbug ou laisser jouer ?','Mindbug or accept?'), 'allocate'=>tr('Répartir l’octonite (${game.queue.first.n})','Distribute octonite (${game.queue.first.n})'),
    'block'=>tr('Bloquer ou laisser passer ?','Block or pass?'), 'hunter'=>tr('Choisis une cible de Chasseur','Choose a Hunter target'),
    'quick'=>tr('Utiliser Rapide ?','Use Fast?'), 'fury'=>tr('Deuxième attaque Furie ?','Second Frenzy attack?'),
    'sacrifice'=>tr('Choisis les créatures à détruire','Choose creatures to defeat'), 'discard4'||'discard_self'=>tr('Choisis une carte à défausser','Choose a card to discard'),
    'deathOrder'=>tr('Ordre des effets Détruit','Order of Defeated effects'), _=>tr('Sélectionne une carte','Select a card'),
  };
  List<Move> get legal=>canChoose?game.legal():const[];
  List<Move> get choices=>selection.confirmations(legal);
  List<CardViewData> get discardOptions{
    if(!{'revive_death','paid_recover','deathOrder'}.contains(game.phase)||!canChoose)return const[];
    final ids=legal.expand((m)=>BattleSelection.ids(m)).toSet();
    return [for(final side in game.sides)for(final c in side.discard)if(ids.contains(c.uid))game.view(c)];
  }
  void _select(CardViewData c){
    if(resolving||thinking||aiTurn)return;
    setState(()=>selection.select(c.id,legal));
  }
  Future<void> _details(String title,List<String> lines) async{
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Scaffold(
      appBar:AppBar(title:Text(title)),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(lines.isEmpty)Text(tr('Aucun événement.','No events.')),
        for(final line in lines)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(line)),
      ])))));
    if(mounted)_scheduleAdvance();
  }
  String shortLabel(Move m)=>switch(m.kind){
    'accept'=>tr('Laisser jouer','Accept'),'mindbug'=>tr('Mindbug !','Mindbug!'),
    'pass'=>tr('Ne pas bloquer','Pass'),'skip'=>tr('Passer','Skip'),
    'direct'=>tr('Attaque normale','Normal attack'),
    'play'=>tr('Poser','Play'),'attack'=>tr('Attaquer','Attack'),
    'action'=>tr('Action','Ability'),'block'=>tr('Bloquer','Block'),
    'hunt'=>tr('Chasser','Hunt'),'token'=>tr('Octonite +1','Octonite +1'),
    'discard'=>tr('Défausser','Discard'),'discard_pair'=>tr('Défausser','Discard'),
    'sacrifice'||'destroy_target'=>tr('Détruire','Defeat'),
    'death'=>tr('Résoudre','Resolve'),'reveal'=>tr('Révéler','Reveal'),
    'revive'=>tr('Jouer','Play'),'recover'=>tr('Reprendre','Recover'),
    'control'=>tr('Contrôler','Take control'),_=>game.label(m),
  };
  String get selectionPrompt=>selection.needsSecond(legal)
    ?(choices.any((m)=>BattleSelection.ids(m).isNotEmpty)?tr('Choisis une action ou une cible','Choose an action or a target'):tr('Sélectionne une deuxième carte','Select a second card')):prompt;
  Future<void> _cardDetails(CardViewData card)async{
    if(resolving||thinking)return;
    await _details(card.name,[
      tr('Puissance : ${card.power}','Power: ${card.power}'),
      if(card.octonite>0)'Octonite : ${card.octonite}',
      if(card.keywords.isNotEmpty)card.keywords.map((k)=>AppLanguage.keyword(k.name)).join(' · '),
      if(card.effect.isNotEmpty)card.effect,
    ]);
  }
  Widget actionArea(){
    final all=choices,e=event;
    final message=error??(resolving?(e?.title??tr('Résolution…','Resolving…')):
      thinking?tr('L’IA réfléchit…','AI thinking…'):paused&&aiTurn?tr('IA en pause','AI paused'):selectionPrompt);
    return SizedBox(height:72,child:Padding(padding:const EdgeInsets.fromLTRB(5,0,5,2),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        SizedBox(height:22,child:Row(children:[
          if(resolving&&e!=null)...[Icon(iconFor(e.kind),size:15,color:colorFor(e.kind)),const SizedBox(width:5)],
          Expanded(child:Tooltip(message:message,child:Text(message,maxLines:1,overflow:TextOverflow.ellipsis,
            style:TextStyle(fontWeight:FontWeight.w700,fontSize:12,color:error!=null?const Color(0xFFE68585):AppTheme.text)))),
          if(coaching&&canChoose)...[
            if(adviceJob!=null)const SizedBox(width:12,height:12,child:CircularProgressIndicator(strokeWidth:1.5))
            else if(adviceError!=null)Tooltip(message:adviceError!,child:const Icon(LucideIcons.info,size:14))
            else if(advice!=null)Text('${advice!.neural?"":"≈"}${advice!.baselinePercent.toStringAsFixed(0)}${advice!.neural?" %":"/100"} · P${advice!.depth}',
              style:const TextStyle(fontSize:11,color:AppTheme.accent)),
            const SizedBox(width:5),
          ],
          if(selectedId!=null)InkWell(onTap:()=>setState(selection.clear),child:const Padding(
            padding:EdgeInsets.symmetric(horizontal:8),child:Icon(LucideIcons.x,size:18))),
        ])),
        Expanded(child:game.winner>=0?Row(children:[
          if(!local)Expanded(child:FilledButton(key:const ValueKey('review-game'),onPressed:resolving?null:_review,child:Text(tr('Revoir la partie','Review game')))),
          if(!local)const SizedBox(width:6),
          Expanded(child:OutlinedButton(onPressed:resolving?null:()=>Navigator.pop(context),child:Text(tr('Retour','Back')))),
        ]):
          resolving?const Center(child:LinearProgressIndicator(minHeight:2)):
          aiTurn?OutlinedButton(onPressed:thinking?_cancel:(){setState(()=>paused=false);_advance();},
            child:Text(thinking?tr('Annuler','Cancel'):tr('Reprendre','Resume'))):
          Row(children:[
            for(final m in all)Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),
              child:FilledButton.tonal(key:ValueKey('confirm-${m.kind}'),style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:5)),
                onPressed:()=>_present(m),child:Column(mainAxisSize:MainAxisSize.min,children:[
                  Text(shortLabel(m),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12),textAlign:TextAlign.center),
                  if(coaching&&advice?.forMove(m)!=null)Text('${estimateDelta(advice!.forMove(m)!.percent-advice!.baselinePercent)} pts',
                    style:TextStyle(fontSize:10,fontWeight:FontWeight.bold,color:estimateColor(advice!.best.percent-advice!.forMove(m)!.percent)))])))),
          ])),
      ],
    )));
  }
  @override Widget build(BuildContext context){
    final p=displayPlayer,o=1-p,own=visible.sides[p],enemy=visible.sides[o];
    return Scaffold(appBar:AppBar(toolbarHeight:40,title:Text(
      local?tr('Partie locale','Local game'):widget.mode==AiMode.random?tr('Aléatoire','Random'):
      '${ModelStore.label(widget.modelId)} · ${widget.mode==AiMode.hidden?"ISMCTS":"P${widget.depth}"}${widget.quiescence?"+Q":""}',
      style:const TextStyle(fontSize:15),maxLines:1,overflow:TextOverflow.ellipsis),
      actions:[
        if(coaching)IconButton(tooltip:tr('Actions possibles','Legal actions'),onPressed:canChoose&&advice!=null?_showAdvice:null,icon:const Icon(LucideIcons.chartLine)),
        if(widget.mode==AiMode.minimax)IconButton(tooltip:tr('Information complète','Perfect information'),onPressed:resolving||thinking?null:()=>_details(tr('Information complète','Perfect information'),[
          for(int p=0;p<2;p++)...[
            tr('Joueur ${p+1} · Main : ${game.sides[p].hand.map((c)=>c.def.name).join(", ")}','Player ${p+1} · Hand: ${game.sides[p].hand.map((c)=>c.def.name).join(", ")}'),
            tr('Joueur ${p+1} · Pioche : ${game.sides[p].deck.map((c)=>c.def.name).join(", ")}','Player ${p+1} · Deck: ${game.sides[p].deck.map((c)=>c.def.name).join(", ")}'),
          ],
        ]),icon:const Icon(LucideIcons.eye)),
        IconButton(tooltip:tr('Journal','Log'),onPressed:resolving||thinking?null:()=>_details(tr('Journal du combat','Battle log'),
          journal.reversed.map((e)=>'${e.title} · ${readable(e.detail)}').toList()),icon:const Icon(LucideIcons.history)),
        IconButton(tooltip:sound?tr('Couper les sons','Mute sounds'):tr('Activer les sons','Enable sounds'),onPressed:()=>setState(()=>sound=!sound),
          icon:Icon(sound?LucideIcons.volume2:LucideIcons.volumeX)),
      ]),body:SafeArea(child:Column(children:[
        Expanded(child:AdaptiveBattleBoard(
          enemy:enemy.board.map((c)=>visible.view(c,controller:o)).toList(),
          own:own.board.map((c)=>visible.view(c,controller:p)).toList(),
          hand:own.hand.map((c)=>visible.view(c)).toList(),
          enemyHp:enemy.hp,ownHp:own.hp,enemyBugs:enemy.bugs,ownBugs:own.bugs,
          enemyHand:enemy.hand.length,enemyDeck:enemy.deck.length,ownDeck:own.deck.length,
          enemyDiscard:enemy.discard.length,ownDiscard:own.discard.length,
          enemyName:who(o),ownName:who(p),
          status:tr('Tour ${visible.turn} · ${resolving?"Résolution":who(game.active)}','Turn ${visible.turn} · ${resolving?"Resolving":who(game.active)}'),
          targets:selection.targets(legal),selectedIds:selection.selected,
          advice:cardAdvice,recommended:coaching&&canChoose&&advice!=null?BattleSelection.ids(advice!.best.move):const{},
          pending:visible.pending==null?null:visible.view(visible.pending!),discardOptions:discardOptions,
          collisionTargetId:event?.targetId,directTargetIsEnemy:event?.targetPlayer==null?null:event!.targetPlayer==o,
          highlight:selectedId??event?.card?.id??((game.phase=='block'||game.phase=='hunter')?game.queue.first.id:null),onCard:resolving?null:_select,onCardDetails:resolving||thinking?null:_cardDetails,
          animatedId:event?.card?.id,animationKind:event?.kind,animationSerial:serial,
          animationColor:colorFor(event?.kind??'turn'),
        )),
        const Divider(height:1),actionArea(),
      ])));
  }
}
