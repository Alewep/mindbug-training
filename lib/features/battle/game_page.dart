import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../engine/game_engine.dart';
import '../../ai/search.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/cards/creature_card.dart';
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
  bool thinking=false,paused=false,resolving=false,sound=true,stepByStep=false,choosing=false;
  int ticket=0,eventIndex=0,eventCount=0;
  String? error;
  BattleEvent? event;
  Completer<void>? gate;
  final random=Random();
  final List<BattleEvent> journal=[];
  static const audio=MethodChannel('mindbug_training/battle_audio');
  bool get local=>widget.mode==AiMode.local;
  bool get aiTurn=>!local&&game.winner<0&&game.actor==1;
  bool get canChoose=>!thinking&&!resolving&&!choosing&&!aiTurn&&game.winner<0;
  String who(int p)=>local?'Joueur ${p+1}':p==0?'Toi':'IA';
  @override void initState(){
    super.initState();game=widget.game.clone();visible=game;displayPlayer=local?game.actor:0;
    WidgetsBinding.instance.addPostFrameCallback((_)=>_advance());
  }
  @override void dispose(){ticket++;job?.cancel();_continue();super.dispose();}
  void _continue(){final g=gate;if(g!=null&&!g.isCompleted)g.complete();}
  Future<void> _sound(String kind) async{
    if(!sound)return;
    try{await audio.invokeMethod<void>('play',{'kind':kind});}
    on PlatformException{/* Audio must never interrupt a game. */}
    on MissingPluginException{/* Widget tests / unsupported platform. */}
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
  String readable(String s){
    if(local)return s;
    return s.replaceAll('Joueur 1','Toi').replaceAll('Joueur 2','IA');
  }
  Future<void> _present(Move m) async{
    if(!mounted||resolving||!game.legal().contains(m))return;
    final frames=<({BattleEvent event,Game state})>[];
    final prior=game;
    setState((){resolving=true;thinking=false;error=null;eventIndex=0;});
    try{
      final result=prior.after(m,onEvent:(event,state)=>frames.add((event:event,state:state.clone())));
      if(frames.isEmpty){
        frames.add((event:BattleEvent('turn',prior.label(m),'${who(prior.actor)} a pris sa décision.'),state:result));
      }
      eventCount=frames.length;
      for(final f in frames){
        if(!mounted)return;
        final wait=Completer<void>();gate=wait;
        setState((){
          event=f.event;visible=f.state;eventIndex++;
          journal.add(f.event);if(journal.length>180)journal.removeAt(0);
        });
        unawaited(_sound(f.event.kind));
        if(stepByStep){await wait.future;}
        else{
          await Future.any<void>([wait.future,Future<void>.delayed(Duration(milliseconds:
            f.event.kind=='turn'?850:f.event.kind=='effect'?2900:f.event.card==null?1600:2300))]);
        }
        if(!mounted)return;
      }
      setState((){
        game=result;visible=result;event=null;resolving=false;gate=null;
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
    if(!mounted||thinking||resolving||choosing||paused||game.winner>=0)return;
    if(ModalRoute.of(context)?.isCurrent==false)return;
    if(!aiTurn){
      if(game.phase!='turn')await _openChoices();
      return;
    }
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
    'finished'=>game.winner==2?'Égalité':local?'Joueur ${game.winner+1} gagne':game.winner==0?'Victoire !':'Défaite',
    'mindbug'=>'Utiliser un Mindbug ?', 'allocate'=>'Répartir l’octonite (${game.queue.first.n})',
    'block'=>'Bloquer ou laisser passer ?', 'hunter'=>'Choisir une cible de Chasseur',
    'quick'=>'Utiliser Rapide ?', 'fury'=>'Deuxième attaque Furie ?',
    'sacrifice'=>'Choisir les créatures à détruire', 'discard4'||'discard_self'=>'Choisir la carte à défausser',
    'deathOrder'=>'Choisir l’ordre des effets Détruit', _=>'Choisis une carte ou une action',
  };
  CardViewData? get decisionCard{
    if(game.pending!=null)return game.view(game.pending!);
    if(game.queue.isEmpty)return null;
    final c=game.board(game.queue.first.id);
    return c==null?null:game.view(c,controller:game.owner(c.uid));
  }
  Future<void> _openChoices({CardViewData? card}) async{
    if(!canChoose)return;
    final all=game.legal();
    final filtered=card==null?all:all.where((m)=>m.a==card.id||m.b==card.id).toList();
    final detail=card??decisionCard;
    setState(()=>choosing=true);
    final move=await showDialog<Move>(context:context,builder:(context)=>_ChoiceDialog(
      title:card?.name??prompt,card:detail,moves:filtered,
      label:game.label,icon:game.phase=='mindbug'?LucideIcons.brain:LucideIcons.swords,
    ));
    if(!mounted)return;
    setState(()=>choosing=false);
    if(move!=null&&game.legal().contains(move))await _present(move);
  }
  Future<void> _inspect(CardViewData card) async{
    if(resolving||choosing)return;
    if(canChoose){await _openChoices(card:card);return;}
    await showDialog<void>(context:context,builder:(context)=>_ChoiceDialog(
      title:card.name,card:card,moves:const[],label:game.label,icon:LucideIcons.info));
    if(mounted)_scheduleAdvance();
  }
  void _history() async {await showDialog<void>(context:context,builder:(context)=>_TextPages(
    title:'Journal du combat',lines:journal.reversed.map((e)=>'${e.title} · ${readable(e.detail)}').toList()));if(mounted)_scheduleAdvance();}
  void _fullInfo() async {await showDialog<void>(context:context,builder:(context)=>_TextPages(
    title:'Information complète',lines:[
      for(int p=0;p<2;p++)...[
        'Joueur ${p+1} · Main : ${game.sides[p].hand.map((c)=>c.def.name).join(", ")}',
        'Joueur ${p+1} · Pioche : ${game.sides[p].deck.map((c)=>c.def.name).join(", ")}',
      ],
    ]));if(mounted)_scheduleAdvance();}
  void _settings() async {await showDialog<void>(context:context,builder:(context)=>StatefulBuilder(
    builder:(context,localSet)=>AlertDialog(title:const Text('Combat'),content:Column(mainAxisSize:MainAxisSize.min,children:[
      SwitchListTile(title:const Text('Sons'),value:sound,onChanged:(v){setState(()=>sound=v);localSet((){});}),
      SwitchListTile(title:const Text('Événements pas à pas'),subtitle:const Text('Valider chaque annonce'),value:stepByStep,
        onChanged:(v){setState(()=>stepByStep=v);localSet((){});}),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Fermer'))])));if(mounted)_scheduleAdvance();}
  Widget _eventOverlay(BattleEvent e)=>Positioned.fill(child:Material(color:Colors.black.withValues(alpha:.72),
    child:Center(child:Padding(padding:const EdgeInsets.all(14),child:ConstrainedBox(
      constraints:const BoxConstraints(maxWidth:380),child:Container(
        padding:const EdgeInsets.all(14),decoration:BoxDecoration(
          color:AppTheme.surface,border:Border.all(color:colorFor(e.kind),width:1.5),borderRadius:BorderRadius.circular(14)),
        child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[Icon(iconFor(e.kind),color:colorFor(e.kind),size:23),const SizedBox(width:8),
            Expanded(child:Text(e.title,style:TextStyle(color:colorFor(e.kind),fontSize:18,fontWeight:FontWeight.w800),maxLines:2)),
            Text('$eventIndex/$eventCount',style:const TextStyle(color:AppTheme.muted,fontSize:11)),
          ]),
          const SizedBox(height:10),
          if(e.card!=null)Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
            CreatureCard(card:e.card!,width:78),
            const SizedBox(width:12),
            Expanded(child:Text(readable(e.detail),maxLines:8,overflow:TextOverflow.ellipsis)),
          ])else Text(readable(e.detail),maxLines:5,overflow:TextOverflow.ellipsis),
          const SizedBox(height:12),
          FilledButton(onPressed:_continue,child:Text(stepByStep?'Continuer':'Suivant')),
        ]),
      ),
    )))));
  @override Widget build(BuildContext context){
    final p=displayPlayer,o=1-p,own=visible.sides[p],enemy=visible.sides[o];
    final legal=canChoose?game.legal():const<Move>[];
    final pending=game.pending;
    return Scaffold(appBar:AppBar(toolbarHeight:44,title:Text(
      local?'Partie locale':widget.mode==AiMode.hidden?'ISMCTS':'Minimax',style:const TextStyle(fontSize:17)),
      actions:[
        if(widget.mode==AiMode.minimax)IconButton(tooltip:'Information complète',onPressed:resolving?null:_fullInfo,icon:const Icon(LucideIcons.eye)),
        IconButton(tooltip:'Journal',onPressed:resolving?null:_history,icon:const Icon(LucideIcons.history)),
        IconButton(tooltip:'Réglages du combat',onPressed:resolving?null:_settings,icon:const Icon(LucideIcons.settings)),
      ]),body:SafeArea(child:Stack(children:[
        Column(children:[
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
            highlight:event?.card?.id,onCard:resolving?null:_inspect,
          )),
          const Divider(height:1),
          Padding(padding:const EdgeInsets.fromLTRB(8,3,8,4),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(resolving?'Résolution en cours…':thinking?'L’IA réfléchit…':paused?'IA en pause':prompt,
              maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12)),
            if(error!=null)Text(error!,maxLines:1,overflow:TextOverflow.ellipsis),
            if(thinking)const LinearProgressIndicator(minHeight:2),
            SizedBox(height:42,child:game.winner>=0?
              FilledButton(onPressed:resolving?null:()=>Navigator.pop(context),child:const Text('Retour')):
              aiTurn?OutlinedButton(onPressed:resolving?null:thinking?_cancel:(){
                setState(()=>paused=false);_advance();
              },child:Text(thinking?'Annuler la recherche':'Reprendre l’IA')):
              FilledButton(onPressed:canChoose?()=>_openChoices():null,
                child:Text(pending!=null?'Réagir · ${pending.def.name}':'Actions disponibles (${legal.length})',
                  maxLines:1,overflow:TextOverflow.ellipsis))),
          ])),
        ]),
        if(event!=null)_eventOverlay(event!),
      ])));
  }
}
/// Fixed-page decision panel: no scroll or zoom needed; always exposes all legal actions.
class _ChoiceDialog extends StatefulWidget{
  final String title;
  final CardViewData? card;
  final List<Move> moves;
  final String Function(Move) label;
  final IconData icon;
  const _ChoiceDialog({required this.title,required this.card,required this.moves,required this.label,required this.icon});
  @override State<_ChoiceDialog> createState()=>_ChoiceDialogState();
}
class _ChoiceDialogState extends State<_ChoiceDialog>{
  int page=0;
  @override Widget build(BuildContext context){
    final total=max(1,(widget.moves.length+2)~/3);
    return AlertDialog(
      insetPadding:const EdgeInsets.symmetric(horizontal:14,vertical:12),
      title:Row(children:[Icon(widget.icon,color:AppTheme.accent),const SizedBox(width:8),
        Expanded(child:Text(widget.title,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:19)))]),
      content:SizedBox(width:330,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(widget.card!=null)Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          CreatureCard(card:widget.card!,width:78),
          const SizedBox(width:12),Expanded(child:Text(
            widget.card!.effect.isEmpty?'Aucun effet textuel.':widget.card!.effect,
            style:const TextStyle(fontSize:13))),
        ]),
        if(widget.card!=null)const SizedBox(height:8),
        if(widget.moves.isEmpty)const Text('Aucune action disponible pour cette carte.'),
        for(final move in widget.moves.skip(page*3).take(3))
          Padding(padding:const EdgeInsets.only(bottom:4),child:FilledButton.tonal(
            onPressed:()=>Navigator.pop(context,move),child:Text(widget.label(move),maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center))),
        if(total>1)Row(mainAxisAlignment:MainAxisAlignment.center,children:[
          IconButton(onPressed:page>0?()=>setState(()=>page--):null,icon:const Icon(LucideIcons.chevronLeft)),
          Text('${page+1} / $total'),
          IconButton(onPressed:page+1<total?()=>setState(()=>page++):null,icon:const Icon(LucideIcons.chevronRight)),
        ]),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Fermer'))],
    );
  }
}
class _TextPages extends StatefulWidget{
  final String title;
  final List<String> lines;
  const _TextPages({required this.title,required this.lines});
  @override State<_TextPages> createState()=>_TextPagesState();
}
class _TextPagesState extends State<_TextPages>{
  int page=0;
  @override Widget build(BuildContext context){
    final pages=max(1,(widget.lines.length+2)~/3);
    return AlertDialog(title:Text(widget.title),content:Column(mainAxisSize:MainAxisSize.min,children:[
      if(widget.lines.isEmpty)const Text('Aucun événement.'),
      for(final line in widget.lines.skip(page*3).take(3))Padding(padding:const EdgeInsets.symmetric(vertical:6),
        child:Text(line,maxLines:9,overflow:TextOverflow.ellipsis)),
      if(pages>1)Row(mainAxisAlignment:MainAxisAlignment.center,children:[
        IconButton(onPressed:page>0?()=>setState(()=>page--):null,icon:const Icon(LucideIcons.chevronLeft)),
        Text('${page+1} / $pages'),
        IconButton(onPressed:page+1<pages?()=>setState(()=>page++):null,icon:const Icon(LucideIcons.chevronRight)),
      ]),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Fermer'))]);
  }
}
