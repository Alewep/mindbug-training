import '../../ai/neural_model.dart';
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
  const GamePage({super.key,required this.game,required this.mode,required this.depth,this.model,this.modelId='heuristic',this.budgetMs});
  @override State<GamePage> createState()=>_GamePageState();
}
class _GamePageState extends State<GamePage>{
  late Game game,visible;
  late int displayPlayer;
  SearchJob? job;
  bool thinking=false,paused=false,resolving=false,sound=true;
  int ticket=0,serial=0;
  final selection=BattleSelection();
  String? error;
  String? get selectedId=>selection.primary;
  BattleEvent? event,lastEvent;
  final random=Random();
  final List<BattleEvent> journal=[];
  static const audio=MethodChannel('mindbug_training/battle_audio');
  bool get local=>widget.mode==AiMode.local;
  bool get aiTurn=>!local&&game.winner<0&&game.actor==1;
  bool get canChoose=>!thinking&&!resolving&&!aiTurn&&game.winner<0;
  String who(int p)=>local?tr('Joueur ${p+1}','Player ${p+1}'):p==0?tr('Toi','You'):tr('IA','AI');
  @override void initState(){
    super.initState();game=widget.game.clone();visible=game;displayPlayer=local?game.actor:0;
    WidgetsBinding.instance.addPostFrameCallback((_)=>_advance());
  }
  @override void dispose(){ticket++;job?.cancel();super.dispose();}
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
          event=f.event;lastEvent=f.event;serial++;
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
    if(!mounted||thinking||resolving||paused||game.winner>=0||!aiTurn)return;
    if(ModalRoute.of(context)?.isCurrent==false)return;
    final current=++ticket;
    setState((){thinking=true;error=null;});
    if(widget.mode==AiMode.random){
      final moves=game.legal();await _present(moves[random.nextInt(moves.length)]);return;
    }
    final worker=SearchJob();job=worker;
    final duration=widget.budgetMs??switch(widget.depth){1=>350,2=>700,3=>900,5=>1600,_=>2600};
    final request=widget.mode==AiMode.hidden||widget.mode==AiMode.sampled
      ?SearchRequest.hidden(GameObservation.fromGame(game,1),player:1,depth:widget.depth,millis:duration,seed:random.nextInt(1<<30),model:widget.model,sampled:widget.mode==AiMode.sampled)
      :SearchRequest.full(game.clone(),player:1,depth:widget.depth,millis:duration,model:widget.model);
    try{
      final watch=Stopwatch()..start();
      final result=await worker.run(request);
      if(!mounted||current!=ticket)return;
      job=null;
      if(result!=null&&game.legal().contains(result.move)){
        final level=widget.mode==AiMode.hidden?tr('${result.depth} simulations','${result.depth} simulations'):tr('Profondeur ${result.depth}/${widget.depth}','Depth ${result.depth}/${widget.depth}');
        journal.add(BattleEvent('effect',tr('Calcul IA','AI search'), '$level · ${result.nodes} n · ${watch.elapsedMilliseconds} ms'));
        await _present(result.move);
      }
      else{setState((){thinking=false;paused=true;error=tr('Recherche annulée ou action non valide.','Search cancelled or invalid action.');});}
    }catch(e){
      if(!mounted||current!=ticket)return;
      setState((){thinking=false;paused=true;error='$e';job=null;});
    }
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
  CardViewData? get decisionCard{
    if(game.pending!=null)return game.view(game.pending!);
    if(game.queue.isEmpty)return null;
    final c=game.board(game.queue.first.id);
    return c==null?null:game.view(c,controller:game.owner(c.uid));
  }
  CardViewData? get selectedCard{
    if(selectedId==null)return null;
    final c=game.card(selectedId!);
    if(c==null)return null;
    final p=game.owner(c.uid);
    return game.view(c,controller:p<0?null:p);
  }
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
  Widget eventBand(){
    final e=event??lastEvent;
    final kind=e?.kind??'turn';
    final detail=e==null?tr('Les actions apparaissent ici.','Actions appear here.'):readable(e.detail);
    return SizedBox(height:45,child:ClipRect(child:AnimatedSwitcher(
      duration:const Duration(milliseconds:180),
      transitionBuilder:(child,a)=>FadeTransition(opacity:a,child:SlideTransition(
        position:Tween<Offset>(begin:const Offset(0,.18),end:Offset.zero).animate(a),child:child)),
      child:Container(key:ValueKey(serial),padding:const EdgeInsets.symmetric(horizontal:8),
        decoration:BoxDecoration(color:AppTheme.surface,border:Border(left:BorderSide(color:colorFor(kind),width:3))),
        child:Row(children:[
          Icon(iconFor(kind),color:colorFor(kind),size:20),const SizedBox(width:8),
          Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(e?.title??tr('Combat','Battle'),maxLines:1,overflow:TextOverflow.ellipsis,
              style:TextStyle(color:colorFor(kind),fontWeight:FontWeight.w800,fontSize:12)),
            Text(detail,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11)),
          ])),
        ])),
    )));
  }
  Widget actionArea(){
    final all=choices;
    final selected=selectedCard??decisionCard;
    return SizedBox(height:104,child:Padding(padding:const EdgeInsets.fromLTRB(6,2,6,2),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Expanded(child:Text(resolving?tr('Résolution…','Resolving…'):thinking?tr('L’IA réfléchit…','AI thinking…'):paused&&aiTurn?tr('IA en pause','AI paused'):selectionPrompt,
            maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12))),
          if(selectedId!=null)InkWell(onTap:()=>setState(selection.clear),child:const Padding(
            padding:EdgeInsets.symmetric(horizontal:8),child:Icon(LucideIcons.x,size:18))),
        ]),
        SizedBox(height:29,child:Align(alignment:Alignment.centerLeft,child:Text(
          error??(selection.secondary!=null?'${selected?.name??""} + ${game.card(selection.secondary!)?.def.name??""}':selected==null?'': '${selected.name} · P${selected.power} · ${selected.effect.isEmpty?tr("Sans effet textuel","No ability text"):selected.effect}'),
          maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10.5,color:AppTheme.muted)))),
        Expanded(child:game.winner>=0?FilledButton(onPressed:resolving?null:()=>Navigator.pop(context),child:Text(tr('Retour','Back'))):
          aiTurn?OutlinedButton(onPressed:resolving?null:thinking?_cancel:(){setState(()=>paused=false);_advance();},
            child:Text(thinking?tr('Annuler la recherche','Cancel search'):resolving?tr('Résolution…','Resolving…'):tr('Reprendre l’IA','Resume AI'))):
          resolving?const Center(child:LinearProgressIndicator(minHeight:2)):
          Row(children:[
            for(final m in all)Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),
              child:FilledButton.tonal(key:ValueKey('confirm-${m.kind}'),style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:5)),
                onPressed:()=>_present(m),child:Text(shortLabel(m),maxLines:2,overflow:TextOverflow.ellipsis,
                style:const TextStyle(fontSize:12),textAlign:TextAlign.center)))),
            if(all.isEmpty)Expanded(child:Center(child:Text(tr('Sélectionne une carte en surbrillance','Select a highlighted card'),style:const TextStyle(fontSize:11)))),
          ])),
      ],
    )));
  }
  @override Widget build(BuildContext context){
    final p=displayPlayer,o=1-p,own=visible.sides[p],enemy=visible.sides[o];
    return Scaffold(appBar:AppBar(toolbarHeight:44,title:Text(
      local?tr('Partie locale','Local game'):widget.mode==AiMode.random?tr('Aléatoire','Random'):'${widget.modelId=="heuristic"?tr("Heuristique","Heuristic"):widget.modelId=="small"?tr("Réseau léger","Small net"):tr("Réseau profond","Deep net")} · ${widget.mode==AiMode.hidden?"ISMCTS":widget.depth==1?tr("Direct","Greedy"):"D${widget.depth}"}',style:const TextStyle(fontSize:17)),
      actions:[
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
        eventBand(),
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
          pending:visible.pending==null?null:visible.view(visible.pending!),discardOptions:discardOptions,
          collisionTargetId:event?.targetId,directTargetIsEnemy:event?.targetPlayer==null?null:event!.targetPlayer==o,
          highlight:selectedId??event?.card?.id??((game.phase=='block'||game.phase=='hunter')?game.queue.first.id:null),onCard:resolving?null:_select,
          animatedId:event?.card?.id,animationKind:event?.kind,animationSerial:serial,
          animationColor:colorFor(event?.kind??'turn'),
        )),
        const Divider(height:1),actionArea(),
      ])));
  }
}
