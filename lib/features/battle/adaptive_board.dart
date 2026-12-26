import '../../data/app_language.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/cards/creature_card.dart';
import '../../shared/theme/app_theme.dart';

/// A fixed five-slot strip. Card size is a function of the screen, never of card counts.
class BoardFit {
  final double width,rowHeight;
  final int columns;
  const BoardFit(this.width,this.columns,this.rowHeight);
  static const double gap=2;
  static const double barHeight=30;
  static const double centerHeight=20;
  static const double overhead=2*barHeight+centerHeight;
  double get viewportWidth=>columns*width+(columns-1)*gap;
  double height(int n)=>rowHeight;
  static BoardFit calculate(double availableWidth,double availableHeight){
    final horizontal=(availableWidth-4*gap)/5;
    final vertical=math.max(1.0,(availableHeight-overhead)/3);
    final w=math.max(1.0,math.min(160.0,math.min(horizontal,vertical/1.53)));
    // Keep five slots across, but use extra vertical room for the card text.
    return BoardFit(w,5,math.min(vertical,w*2.35));
  }
}
class AdaptiveBattleBoard extends StatefulWidget {
  final List<CardViewData> enemy,own,hand,discardOptions;
  final CardViewData? pending;
  final Set<String> selectedIds;
  final Map<String,double> advice;
  final Set<String> recommended;
  final String? collisionTargetId;
  final bool? directTargetIsEnemy;
  final int enemyHp,ownHp,enemyBugs,ownBugs,enemyHand,enemyDeck,ownDeck,enemyDiscard,ownDiscard;
  final String enemyName,ownName,status;
  final Set<String> targets;
  final String? highlight;
  final String? animatedId, animationKind;
  final int animationSerial;
  final Color animationColor;
  final ValueChanged<CardViewData>? onCard,onCardDetails;
  const AdaptiveBattleBoard({super.key,required this.enemy,required this.own,required this.hand,
    required this.enemyHp,required this.ownHp,required this.enemyBugs,required this.ownBugs,
    required this.enemyHand,required this.enemyDeck,required this.ownDeck,
    required this.enemyDiscard,required this.ownDiscard,required this.enemyName,required this.ownName,
    required this.status,this.targets=const{},this.highlight,this.onCard,this.onCardDetails,this.animatedId,this.animationKind,this.animationSerial=0,this.animationColor=AppTheme.accent,
    this.pending,this.discardOptions=const[],this.selectedIds=const{},this.advice=const{},this.recommended=const{},this.collisionTargetId,this.directTargetIsEnemy});
  @override State<AdaptiveBattleBoard> createState()=>_AdaptiveBattleBoardState();
}
class _AdaptiveBattleBoardState extends State<AdaptiveBattleBoard>{
  final enemyScroll=ScrollController();
  final ownScroll=ScrollController();
  final handScroll=ScrollController();
  final discardScroll=ScrollController();
  @override void dispose(){
    enemyScroll.dispose();ownScroll.dispose();handScroll.dispose();discardScroll.dispose();
    super.dispose();
  }
  List<CardViewData> get enemy=>widget.enemy;
  List<CardViewData> get own=>widget.own;
  List<CardViewData> get hand=>widget.hand;
  List<CardViewData> get discardOptions=>widget.discardOptions;
  CardViewData? get pending=>widget.pending;
  Set<String> get selectedIds=>widget.selectedIds;
  String? get collisionTargetId=>widget.collisionTargetId;
  bool? get directTargetIsEnemy=>widget.directTargetIsEnemy;
  int get enemyHp=>widget.enemyHp;
  int get ownHp=>widget.ownHp;
  int get enemyBugs=>widget.enemyBugs;
  int get ownBugs=>widget.ownBugs;
  int get enemyHand=>widget.enemyHand;
  int get enemyDeck=>widget.enemyDeck;
  int get ownDeck=>widget.ownDeck;
  int get enemyDiscard=>widget.enemyDiscard;
  int get ownDiscard=>widget.ownDiscard;
  String get enemyName=>widget.enemyName;
  String get ownName=>widget.ownName;
  String get status=>widget.status;
  Set<String> get targets=>widget.targets;
  String? get highlight=>widget.highlight;
  String? get animatedId=>widget.animatedId;
  String? get animationKind=>widget.animationKind;
  int get animationSerial=>widget.animationSerial;
  Color get animationColor=>widget.animationColor;
  ValueChanged<CardViewData>? get onCard=>widget.onCard;
  Widget counter(IconData icon,int value,String label,{Color color=AppTheme.muted})=>Tooltip(
    message:label,child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(icon,size:14,color:color),const SizedBox(width:3),
      Text('$value',style:TextStyle(fontSize:12,color:color,fontWeight:FontWeight.w700)),
    ]));
  Widget bar(String name,int hp,int bugs,int hand,int deck,int discard)=>SizedBox(height:BoardFit.barHeight,
    child:Row(children:[
      Expanded(child:Text(name,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:12),maxLines:1,overflow:TextOverflow.ellipsis)),
      counter(LucideIcons.layers,hand,tr('Main','Hand')),const SizedBox(width:7),
      counter(LucideIcons.copy,deck,tr('Pioche','Deck')),const SizedBox(width:7),
      counter(LucideIcons.trash2,discard,tr('Défausse','Discard')),const SizedBox(width:12),
      const Icon(LucideIcons.heart,size:18,color:Color(0xFFE68585)),const SizedBox(width:3),
      AnimatedSwitcher(duration:const Duration(milliseconds:220),child:Text('$hp',key:ValueKey(hp),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17))),const SizedBox(width:9),
      const Icon(LucideIcons.brain,size:18,color:Color(0xFFC6A9EC)),const SizedBox(width:3),
      AnimatedSwitcher(duration:const Duration(milliseconds:220),child:Text('$bugs',key:ValueKey(bugs),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17))),const SizedBox(width:3),
    ]));
  Widget animatedCard(BuildContext context,CardViewData card,double width,{double? height,Set<String> hidden=const{}}){
    final creature=CreatureCard(key:ValueKey(card.id),card:card,width:width,height:height,
      selected:selectedIds.contains(card.id)||highlight==card.id,target:targets.contains(card.id),
      onTap:onCard==null?null:()=>onCard!(card),
      onLongPress:widget.onCardDetails==null?null:()=>widget.onCardDetails!(card));
    final points=widget.advice[card.id];
    final child=points==null?creature:Stack(children:[creature,
      Positioned(bottom:2,left:2,right:2,child:IgnorePointer(child:Container(
        padding:const EdgeInsets.symmetric(vertical:2),decoration:BoxDecoration(
          color:widget.recommended.contains(card.id)?AppTheme.accent:AppTheme.background.withValues(alpha:.94),
          borderRadius:BorderRadius.circular(4)),child:Text('${points>=0?"+":""}${points.toStringAsFixed(0)}',
            textAlign:TextAlign.center,style:TextStyle(fontSize:11,fontWeight:FontWeight.bold,
              color:widget.recommended.contains(card.id)?AppTheme.background:points>=0?AppTheme.accent:const Color(0xFFE68585))))))]);
    if(hidden.contains(card.id))return Opacity(opacity:0,child:ExcludeSemantics(child:IgnorePointer(child:child)));
    if(card.id!=animatedId)return child;
    final reduced=MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      key:ValueKey('event-$animationSerial-${card.id}'),
      duration:Duration(milliseconds:reduced?0:450),
      tween:Tween(begin:0,end:1),
      child:child,
      builder:(context,t,content){
        final pulse=math.sin(t*math.pi);
        final strike=animationKind=='attack'||animationKind=='combat';
        final destroyed=animationKind=='destroy';
        final fade=destroyed?1-t:1.0;
        return Opacity(opacity:fade,child:Transform.translate(
          offset:Offset(strike?math.sin(t*math.pi*4)*3:0,strike?(enemy.any((c)=>c.id==card.id)?5:-5)*pulse:0),
          child:Transform.scale(scale:1+.07*pulse,child:DecoratedBox(
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(9),
              boxShadow:[BoxShadow(color:animationColor.withValues(alpha:.7*pulse),
                blurRadius:9*pulse,spreadRadius:2*pulse)]),
            child:content,
          )),
        ));
      },
    );
  }
  /// Always reserve a full row, even when it is empty. The first card stays in slot one.
  Widget zone(BuildContext context,List<CardViewData> cards,BoardFit fit,String name,ScrollController controller,{Set<String> hidden=const{}}){
    final overflow=cards.length>fit.columns;
    final children=<Widget>[
      for(int j=0;j<cards.length;j++)...[
        if(j>0)const SizedBox(width:BoardFit.gap),
        animatedCard(context,cards[j],fit.width,height:fit.rowHeight,hidden:hidden),
      ],
    ];
    return SizedBox(key:ValueKey('zone-$name'),width:fit.viewportWidth,height:fit.rowHeight,
      child:cards.isEmpty?const SizedBox.expand():
      overflow?Scrollbar(controller:controller,thumbVisibility:true,
        child:SingleChildScrollView(key:ValueKey('scroll-$name'),controller:controller,
          scrollDirection:Axis.horizontal,clipBehavior:Clip.hardEdge,
          physics:collisionTargetId!=null||directTargetIsEnemy!=null?const NeverScrollableScrollPhysics():const ClampingScrollPhysics(),
          child:Row(mainAxisSize:MainAxisSize.min,children:children))):
      Row(children:children));
  }
  /// Match the visible strip positions, including manual horizontal scrolling.
  /// If a combatant is outside the viewport, its temporary impact image enters from that edge.
  Map<String,Rect> cardRects(List<CardViewData> cards,BoardFit fit,double areaWidth,double top,ScrollController controller){
    final result=<String,Rect>{};
    final left=(areaWidth-fit.viewportWidth)/2;
    final maxOffset=math.max(0.0,(cards.length-fit.columns)*(fit.width+BoardFit.gap));
    final offset=cards.length>fit.columns&&controller.hasClients?controller.offset.clamp(0.0,maxOffset).toDouble():0.0;
    for(int i=0;i<cards.length;i++){
      final x=left+i*(fit.width+BoardFit.gap)-offset;
      result[cards[i].id]=Rect.fromLTWH(x.clamp(left,left+fit.viewportWidth-fit.width).toDouble(),top,fit.width,fit.rowHeight);
    }
    return result;
  }
  Widget impact(BuildContext context,Map<String,Rect> rects,double width,double height,double ownBarY){
    final source=animatedId==null?null:rects[animatedId];
    final target=collisionTargetId==null?null:rects[collisionTargetId];
    if(source==null||(target==null&&directTargetIsEnemy==null))return const SizedBox.shrink();
    final cards=[...enemy,...own];
    final a=cards.firstWhere((c)=>c.id==animatedId);
    final b=target==null?null:cards.firstWhere((c)=>c.id==collisionTargetId);
    final h=source.height,w=source.width;
    final middle=target==null?Offset((width-78).clamp(w/2,width-w/2).toDouble(),(directTargetIsEnemy! ? BoardFit.barHeight/2+h/2 : ownBarY-h/2).clamp(h/2,height-h/2).toDouble()):
      Offset((source.center.dx+target.center.dx)/2,(source.center.dy+target.center.dy)/2);
    final direction=target==null?0.0:source.center.dy>target.center.dy?1.0:-1.0;
    final contactA=middle+Offset(0,direction*h/2);
    final contactB=middle-Offset(0,direction*h/2);
    final reduced=MediaQuery.of(context).disableAnimations;
    return IgnorePointer(child:TweenAnimationBuilder<double>(
      key:ValueKey('clash-$animationSerial'),duration:Duration(milliseconds:reduced?0:560),
      tween:Tween(begin:0,end:1),
      builder:(context,t,_){
        final travel=t<.40?Curves.easeIn.transform((t/.40).clamp(0.0,1.0).toDouble()):t<.58?1.0:1-Curves.easeOut.transform(((t-.58)/.42).clamp(0.0,1.0).toDouble());
        final flash=(1-(t-.43).abs()/.14).clamp(0.0,1.0).toDouble();
        final shake=t>=.40&&t<.58?math.sin((t-.40)*80)*3:0.0;
        final ac=Offset.lerp(source.center,contactA,travel)!+Offset(shake,0);
        final bc=target==null?null:Offset.lerp(target.center,contactB,travel)!-Offset(shake,0);
        Widget moving(CardViewData card,Offset center,String key)=>Positioned(
          left:center.dx-w/2,top:center.dy-h/2,
          child:CreatureCard(key:ValueKey(key),card:card,width:w,height:h,target:true));
        return Stack(clipBehavior:Clip.none,children:[
          moving(a,ac,'impact-source'),
          if(b!=null&&bc!=null)moving(b,bc,'impact-target'),
          if(flash>0)Positioned(left:middle.dx-27,top:middle.dy-27,child:Opacity(opacity:flash,
            child:Container(width:54,height:54,decoration:BoxDecoration(shape:BoxShape.circle,
              color:Colors.white.withValues(alpha:.25),boxShadow:[BoxShadow(color:animationColor.withValues(alpha:.8),blurRadius:18)]),
              child:const Icon(LucideIcons.swords,color:Colors.white,size:28)))),
        ]);
      },
    ));
  }
  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,c){
    final areaWidth=math.max(8.0,c.maxWidth-6);
    final fit=BoardFit.calculate(areaWidth,c.maxHeight);
    final free=math.max(0.0,c.maxHeight-BoardFit.overhead-3*fit.rowHeight);
    final ownTop=BoardFit.barHeight+fit.rowHeight+free+BoardFit.centerHeight;
    final rects={...cardRects(enemy,fit,areaWidth,BoardFit.barHeight,enemyScroll),...cardRects(own,fit,areaWidth,ownTop,ownScroll)};
    final hasImpact=animatedId!=null&&rects.containsKey(animatedId)&&
      ((collisionTargetId!=null&&rects.containsKey(collisionTargetId))||directTargetIsEnemy!=null);
    final hidden=<String>{if(hasImpact)animatedId!,if(hasImpact&&collisionTargetId!=null)collisionTargetId!};
    // A temporary overlay does not participate in row sizing or reposition cards.
    final overlayWidth=math.min(156.0,math.min(areaWidth-16,math.min(fit.width*2,math.max(1.0,(c.maxHeight-36)/1.53))));
    final fieldCenter=(BoardFit.barHeight+fit.rowHeight+ownTop)/2;
    return MediaQuery.withClampedTextScaling(maxScaleFactor:1,child:Padding(padding:const EdgeInsets.symmetric(horizontal:3),
      child:Stack(children:[
        Column(children:[
          bar(enemyName,enemyHp,enemyBugs,enemyHand,enemyDeck,enemyDiscard),
          zone(context,enemy,fit,'enemy',enemyScroll,hidden:hidden),const Spacer(),
          SizedBox(height:BoardFit.centerHeight,child:Row(children:[
            const Expanded(child:Divider()),const SizedBox(width:6),
            Flexible(flex:5,child:Text(status,maxLines:1,overflow:TextOverflow.ellipsis,
              style:const TextStyle(fontSize:11,fontWeight:FontWeight.w800,color:AppTheme.accent))),
            const SizedBox(width:6),const Expanded(child:Divider()),
          ])),
          const Spacer(),zone(context,own,fit,'own',ownScroll,hidden:hidden),
          bar(ownName,ownHp,ownBugs,hand.length,ownDeck,ownDiscard),
          zone(context,hand,fit,'hand',handScroll),
        ]),
        if(hasImpact)Positioned.fill(child:impact(context,rects,areaWidth,c.maxHeight,ownTop+fit.rowHeight+BoardFit.barHeight/2)),
        if(pending!=null)Positioned(left:0,right:0,top:fieldCenter-(overlayWidth*1.53+36)/2,height:overlayWidth*1.53+36,child:Center(
          child:Container(key:const ValueKey('mindbug-overlay'),padding:const EdgeInsets.all(6),
            decoration:BoxDecoration(color:AppTheme.surface,borderRadius:BorderRadius.circular(12),
              border:Border.all(color:const Color(0xFFC6A9EC),width:2),
              boxShadow:const [BoxShadow(color:Colors.black54,blurRadius:12,spreadRadius:2)]),
            child:Column(mainAxisSize:MainAxisSize.min,children:[
              Text(tr('Mindbug ?','Mindbug?'),style:const TextStyle(color:Color(0xFFC6A9EC),fontWeight:FontWeight.bold,fontSize:12)),
              CreatureCard(key:ValueKey(pending!.id),card:pending!,width:overlayWidth,
                onLongPress:widget.onCardDetails==null?null:()=>widget.onCardDetails!(pending!)),
            ]),
          ),
        )),
        if(discardOptions.isNotEmpty)Positioned(left:0,right:0,top:fieldCenter-(fit.rowHeight+32)/2,height:fit.rowHeight+32,child:Center(child:Container(
          key:const ValueKey('discard-overlay'),padding:const EdgeInsets.symmetric(vertical:6),
          decoration:BoxDecoration(color:AppTheme.surface,border:Border.all(color:AppTheme.accent),borderRadius:BorderRadius.circular(10)),
          child:Column(mainAxisSize:MainAxisSize.min,children:[
            Text(tr('DÉFAUSSE · CIBLES','DISCARD · TARGETS'),style:const TextStyle(fontSize:10,color:AppTheme.muted,fontWeight:FontWeight.bold)),
            zone(context,discardOptions,fit,'discard',discardScroll),
          ]),
        ))),
      ])));
  });
}
