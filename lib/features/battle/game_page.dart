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

class GamePage extends StatefulWidget {
  final Game game;
  final AiMode mode;
  final int depth;
  const GamePage({super.key,required this.game,required this.mode,required this.depth});
  @override State<GamePage> createState()=>_GamePageState();
}
class _GamePageState extends State<GamePage>{
  late Game game,visible;
  late int displayPlayer;
  SearchJob? job;
  bool thinking=false,paused=false,resolving=false,sound=true;
  int ticket=0,serial=0,page=0;
  String? error;
  String? selectedId;
  BattleEvent? event,lastEvent;
  final random=Random();
  final List<BattleEvent> journal=[];
  static const audio=MethodChannel('mindbug_training/battle_audio');
  bool get local=>widget.mode==AiMode.local;
  bool get aiTurn=>!local&&game.winner<0&&game.actor==1;
  bool get canChoose=>!thinking&&!resolving&&!aiTurn&&game.winner<0;
  String who(int p)=>local?'Joueur ${p+1}':p==0?'Toi':'IA';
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
  String readable(String s)=>local?s:s.replaceAll('Joueur 1','Toi').replaceAll('Joueur 2','IA');
  Future<void> _present(Move m) async{
    if(!mounted||resolving||!game.legal().contains(m))return;
    final frames=<({BattleEvent event,Game state})>[];
    final prior=game;
    setState((){resolving=true;thinking=false;error=null;selectedId=null;page=0;});
    try{
      final result=prior.after(m,onEvent:(event,state)=>frames.add((event:event,state:state.clone())));
      if(frames.isEmpty){
        frames.add((event:BattleEvent('turn',prior.label(m),'${who(prior.actor)} a pris sa décision.'),state:result));
      }
      for(final f in frames){
        if(!mounted)return;
        final reduced=MediaQuery.of(context).disableAnimations;
        // Hold the previous public field for a brief destruction fade.
        setState((){
          event=f.event;lastEvent=f.event;serial++;
          if(f.event.kind!='destroy')visible=f.state;
          journal.add(f.event);if(journal.length>180)journal.removeAt(0);
        });
        unawaited(_sound(f.event.kind));
        await Future<void>.delayed(Duration(milliseconds:reduced?80:
          f.event.kind=='turn'?320:f.event.kind=='effect'?850:550));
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
      setState((){visible=prior;event=null;resolving=false;error='Résolution impossible : $e';paused=true;});
    }
  }
  void _scheduleAdvance()=>WidgetsBinding.instance.addPostFrameCallback((_)=>_advance());
  Future<void> _advance() async{
    if(!mounted||thinking||resolving||paused||game.winner>=0||!aiTurn)return;
    if(ModalRoute.of(context)?.isCurrent==false)return;
    final current=++ticket;
    final worker=SearchJob();job=worker;
    setState((){thinking=true;error=null;});
    final duration=switch(widget.depth){3=>350,5=>1100,_=>2600};
    final request=widget.mode==AiMode.hidden
      ?SearchRequest.hidden(GameObservation.fromGame(game,1),player:1,depth:widget.depth,millis:duration,seed:random.nextInt(1<<30))
      :SearchRequest.full(game.clone(),player:1,depth:widget.depth,millis:duration);
    try{
      final result=await worker.run(request);
      if(!mounted||current!=ticket)return;
      job=null;
      if(result!=null&&game.legal().contains(result.move)){await _present(result.move);}
      else{setState((){thinking=false;paused=true;error='Recherche annulée ou action non valide.';});}
    }catch(e){
      if(!mounted||current!=ticket)return;
      setState((){thinking=false;paused=true;error='$e';job=null;});
    }
  }
  void _cancel(){ticket++;job?.cancel();job=null;setState((){thinking=false;paused=true;});}
  String get prompt=>switch(game.phase){
    'garden_discard'=>'Choisir une carte à défausser',
    'reveal_wipe'=>'Révéler une carte ou passer',
    'copy_play'=>'Choisir un effet Jouer à copier',
    'revive_death'=>'Choisir une créature dans une défausse',
    'paid_recover'=>'Reprendre une carte de votre défausse',
    'death_token_target'=>'Choisir un ennemi avec octonite',
    'marmite_token'=>'Placer une octonite',
    'discard_control'=>'Choisir deux cartes à défausser ou passer',
    'control_target'=>'Choisir une créature à contrôler',
    'finished'=>game.winner==2?'Égalité':local?'Joueur ${game.winner+1} gagne':game.winner==0?'Victoire !':'Défaite',
    'mindbug'=>'Mindbug ou laisser jouer ?', 'allocate'=>'Répartir l’octonite (${game.queue.first.n})',
    'block'=>'Bloquer ou laisser passer ?', 'hunter'=>'Choisis une cible de Chasseur',
    'quick'=>'Utiliser Rapide ?', 'fury'=>'Deuxième attaque Furie ?',
    'sacrifice'=>'Choisis les créatures à détruire', 'discard4'||'discard_self'=>'Choisis une carte à défausser',
    'deathOrder'=>'Ordre des effets Détruit', _=>'Sélectionne une carte',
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
  List<Move> get choices{
    final all=legal;
    if(selectedId==null)return all;
    final matches=all.where((m)=>m.a==selectedId||m.b==selectedId||m.a.isEmpty&&m.b.isEmpty).toList();
    return matches.isEmpty?all:matches;
  }
  void _select(CardViewData c){
    if(resolving)return;
    setState((){selectedId=selectedId==c.id?null:c.id;page=0;});
  }
  Future<void> _details(String title,List<String> lines) async{
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Scaffold(
      appBar:AppBar(title:Text(title)),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
        if(lines.isEmpty)const Text('Aucun événement.'),
        for(final line in lines)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(line)),
      ])))));
    if(mounted)_scheduleAdvance();
  }
  String shortLabel(Move m)=>switch(m.kind){
    'accept'=>'Laisser jouer','mindbug'=>'Mindbug !','pass'=>'Ne pas bloquer','skip'=>'Passer',
    'direct'=>'Attaque normale',_=>game.label(m),
  };
  Widget eventBand(){
    final e=event??lastEvent;
    final kind=e?.kind??'turn';
    final detail=e==null?'Les actions apparaissent ici.':readable(e.detail);
    return SizedBox(height:45,child:ClipRect(child:AnimatedSwitcher(
      duration:const Duration(milliseconds:180),
      transitionBuilder:(child,a)=>FadeTransition(opacity:a,child:SlideTransition(
        position:Tween<Offset>(begin:const Offset(0,.18),end:Offset.zero).animate(a),child:child)),
      child:Container(key:ValueKey(serial),padding:const EdgeInsets.symmetric(horizontal:8),
        decoration:BoxDecoration(color:AppTheme.surface,border:Border(left:BorderSide(color:colorFor(kind),width:3))),
        child:Row(children:[
          Icon(iconFor(kind),color:colorFor(kind),size:20),const SizedBox(width:8),
          Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(e?.title??'Combat',maxLines:1,overflow:TextOverflow.ellipsis,
              style:TextStyle(color:colorFor(kind),fontWeight:FontWeight.w800,fontSize:12)),
            Text(detail,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11)),
          ])),
        ])),
    )));
  }
  Widget actionArea(){
    final all=choices;
    final pages=max(1,(all.length+1)~/2);
    final current=page.clamp(0,pages-1).toInt();
    final selected=selectedCard??decisionCard;
    return SizedBox(height:104,child:Padding(padding:const EdgeInsets.fromLTRB(6,2,6,2),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Expanded(child:Text(resolving?'Résolution…':thinking?'L’IA réfléchit…':paused&&aiTurn?'IA en pause':prompt,
            maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12))),
          if(selectedId!=null)InkWell(onTap:()=>setState((){selectedId=null;page=0;}),child:const Padding(
            padding:EdgeInsets.symmetric(horizontal:8),child:Icon(LucideIcons.x,size:18))),
        ]),
        SizedBox(height:29,child:Align(alignment:Alignment.centerLeft,child:Text(
          error??(selected==null?'': '${selected.name} · P${selected.power} · ${selected.effect.isEmpty?"Sans effet textuel":selected.effect}'),
          maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10.5,color:AppTheme.muted)))),
        Expanded(child:game.winner>=0?FilledButton(onPressed:resolving?null:()=>Navigator.pop(context),child:const Text('Retour')):
          aiTurn?OutlinedButton(onPressed:resolving?null:thinking?_cancel:(){setState(()=>paused=false);_advance();},
            child:Text(thinking?'Annuler la recherche':resolving?'Résolution…':'Reprendre l’IA')):
          resolving?const Center(child:LinearProgressIndicator(minHeight:2)):
          Row(children:[
            if(pages>1)IconButton(constraints:const BoxConstraints.tightFor(width:30),padding:EdgeInsets.zero,
              tooltip:'Actions précédentes',onPressed:current>0?()=>setState(()=>page=current-1):null,icon:const Icon(LucideIcons.chevronLeft,size:20)),
            for(final m in all.skip(current*2).take(2))Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:2),
              child:FilledButton.tonal(style:FilledButton.styleFrom(padding:const EdgeInsets.symmetric(horizontal:5)),
                onPressed:()=>_present(m),child:Text(shortLabel(m),maxLines:2,overflow:TextOverflow.ellipsis,
                style:const TextStyle(fontSize:11),textAlign:TextAlign.center)))),
            if(all.isEmpty)const Expanded(child:Center(child:Text('Aucune action',style:TextStyle(fontSize:11)))),
            if(pages>1)IconButton(constraints:const BoxConstraints.tightFor(width:30),padding:EdgeInsets.zero,
              tooltip:'Actions suivantes ${current+1}/$pages',onPressed:current+1<pages?()=>setState(()=>page=current+1):null,icon:const Icon(LucideIcons.chevronRight,size:20)),
          ])),
      ],
    )));
  }
  @override Widget build(BuildContext context){
    final p=displayPlayer,o=1-p,own=visible.sides[p],enemy=visible.sides[o];
    return Scaffold(appBar:AppBar(toolbarHeight:44,title:Text(
      local?'Partie locale':widget.mode==AiMode.hidden?'ISMCTS':'Minimax',style:const TextStyle(fontSize:17)),
      actions:[
        if(widget.mode==AiMode.minimax)IconButton(tooltip:'Information complète',onPressed:resolving||thinking?null:()=>_details('Information complète',[
          for(int p=0;p<2;p++)...[
            'Joueur ${p+1} · Main : ${game.sides[p].hand.map((c)=>c.def.name).join(", ")}',
            'Joueur ${p+1} · Pioche : ${game.sides[p].deck.map((c)=>c.def.name).join(", ")}',
          ],
        ]),icon:const Icon(LucideIcons.eye)),
        IconButton(tooltip:'Journal',onPressed:resolving||thinking?null:()=>_details('Journal du combat',
          journal.reversed.map((e)=>'${e.title} · ${readable(e.detail)}').toList()),icon:const Icon(LucideIcons.history)),
        IconButton(tooltip:sound?'Couper les sons':'Activer les sons',onPressed:()=>setState(()=>sound=!sound),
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
          status:'Tour ${visible.turn} · ${resolving?"Résolution":who(game.active)}',
          targets:legal.expand((m)=>[m.a,m.b]).where((id)=>id.isNotEmpty).toSet(),
          highlight:selectedId??event?.card?.id,onCard:resolving?null:_select,
          animatedId:event?.card?.id,animationKind:event?.kind,animationSerial:serial,
          animationColor:colorFor(event?.kind??'turn'),
        )),
        const Divider(height:1),actionArea(),
      ])));
  }
}
