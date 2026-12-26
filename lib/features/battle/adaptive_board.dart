import '../../data/app_language.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/cards/card_view_data.dart';
import '../../shared/cards/creature_card.dart';
import '../../shared/theme/app_theme.dart';

/// One board layout for all phone sizes, without a scrollable surface.
/// Cards have one common width across every zone; dense fields wrap.
class BoardFit {
  final double width;
  final int columns;
  const BoardFit(this.width,this.columns);
  static const double gap=4;
  static const double overhead=117;
  int rows(int n)=>n==0?0:(n+columns-1)~/columns;
  double height(int n)=>n==0?18:rows(n)*width*1.53+(rows(n)-1)*gap;
  static BoardFit calculate(double availableWidth,double availableHeight,List<int> counts,{double extraOverhead=0}){
    final maxW=math.min(138.0,availableWidth);
    for(double w=maxW;w>=8;w-=1){
      final cols=math.max(1,((availableWidth+gap)/(w+gap)).floor());
      final f=BoardFit(w,cols);
      if(overhead+extraOverhead+counts.fold<double>(0,(s,n)=>s+f.height(n))<=availableHeight)return f;
    }
    return BoardFit(math.min(8.0,availableWidth),math.max(1,((availableWidth+gap)/12).floor()));
  }
}
class AdaptiveBattleBoard extends StatelessWidget {
  final List<CardViewData> enemy,own,hand,discardOptions;
  final CardViewData? pending;
  final Set<String> selectedIds;
  final String? collisionTargetId;
  final bool? directTargetIsEnemy;
  final int enemyHp,ownHp,enemyBugs,ownBugs,enemyHand,enemyDeck,ownDeck,enemyDiscard,ownDiscard;
  final String enemyName,ownName,status;
  final Set<String> targets;
  final String? highlight;
  final String? animatedId, animationKind;
  final int animationSerial;
  final Color animationColor;
  final ValueChanged<CardViewData>? onCard;
  const AdaptiveBattleBoard({super.key,required this.enemy,required this.own,required this.hand,
    required this.enemyHp,required this.ownHp,required this.enemyBugs,required this.ownBugs,
    required this.enemyHand,required this.enemyDeck,required this.ownDeck,
    required this.enemyDiscard,required this.ownDiscard,required this.enemyName,required this.ownName,
    required this.status,this.targets=const{},this.highlight,this.onCard,this.animatedId,this.animationKind,this.animationSerial=0,this.animationColor=AppTheme.accent,
    this.pending,this.discardOptions=const[],this.selectedIds=const{},this.collisionTargetId,this.directTargetIsEnemy});
  Widget bar(String name,int hp,int bugs,int hand,int deck,int discard)=>SizedBox(height:37,
    child:Row(children:[
      Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(name,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:13),maxLines:1),
        Text(tr('Main $hand · Pioche $deck · Défausse $discard','Hand $hand · Deck $deck · Discard $discard'),style:const TextStyle(color:AppTheme.muted,fontSize:10),maxLines:1,overflow:TextOverflow.ellipsis),
      ])),
      const Icon(LucideIcons.heart,size:18,color:Color(0xFFE68585)),const SizedBox(width:4),
      AnimatedSwitcher(duration:const Duration(milliseconds:220),child:Text('$hp',key:ValueKey(hp),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18))),const SizedBox(width:12),
      const Icon(LucideIcons.brain,size:18,color:Color(0xFFC6A9EC)),const SizedBox(width:4),
      AnimatedSwitcher(duration:const Duration(milliseconds:220),child:Text('$bugs',key:ValueKey(bugs),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18))),const SizedBox(width:4),
    ]));
  Widget animatedCard(BuildContext context,CardViewData card,double width,{Set<String> hidden=const{}}){
    final child=CreatureCard(key:ValueKey(card.id),card:card,width:width,
      selected:selectedIds.contains(card.id)||highlight==card.id,target:targets.contains(card.id),
      onTap:onCard==null?null:()=>onCard!(card));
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
  Widget zone(BuildContext context,List<CardViewData> cards,BoardFit fit,{Set<String> hidden=const{}})=>SizedBox(height:fit.height(cards.length),
    child:cards.isEmpty?Center(child:Text(tr('Terrain vide','Empty board'),style:const TextStyle(color:AppTheme.muted,fontSize:11))):
      Column(mainAxisSize:MainAxisSize.min,children:[
        for(int i=0;i<fit.rows(cards.length);i++)...[
          if(i>0)const SizedBox(height:BoardFit.gap),
          Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            for(int j=i*fit.columns;j<math.min((i+1)*fit.columns,cards.length);j++)...[
              if(j>i*fit.columns)const SizedBox(width:BoardFit.gap),
              animatedCard(context,cards[j],fit.width,hidden:hidden),
            ],
          ]),
        ],
      ]));
  /// Exact card coordinates in the same fixed-size rows as [zone].
  Map<String,Rect> cardRects(List<CardViewData> cards,BoardFit fit,double areaWidth,double top){
    final result=<String,Rect>{};
    for(int i=0;i<cards.length;i++){
      final row=i~/fit.columns,col=i%fit.columns;
      final n=math.min(fit.columns,cards.length-row*fit.columns);
      final rowWidth=n*fit.width+(n-1)*BoardFit.gap;
      result[cards[i].id]=Rect.fromLTWH((areaWidth-rowWidth)/2+col*(fit.width+BoardFit.gap),
        top+row*(fit.width*1.53+BoardFit.gap),fit.width,fit.width*1.53);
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
    final middle=target==null?Offset((width-78).clamp(w/2,width-w/2).toDouble(),(directTargetIsEnemy! ? 18+h/2 : ownBarY-h/2).clamp(h/2,height-h/2).toDouble()):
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
          child:CreatureCard(key:ValueKey(key),card:card,width:w,target:true));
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
    final areaWidth=math.max(8.0,c.maxWidth-12);
    final extra=discardOptions.isEmpty?0.0:19.0;
    final fit=BoardFit.calculate(areaWidth,c.maxHeight,[enemy.length,own.length,hand.length,
      if(pending!=null)1,if(discardOptions.isNotEmpty)discardOptions.length],extraOverhead:extra);
    final pendingHeight=pending==null?0.0:fit.height(1);
    final discardHeight=discardOptions.isEmpty?0.0:fit.height(discardOptions.length)+extra;
    final free=math.max(0.0,c.maxHeight-BoardFit.overhead-fit.height(enemy.length)-fit.height(own.length)-fit.height(hand.length)-pendingHeight-discardHeight);
    final ownTop=37+fit.height(enemy.length)+free+24+pendingHeight;
    final rects={...cardRects(enemy,fit,areaWidth,37),...cardRects(own,fit,areaWidth,ownTop)};
    final hasImpact=animatedId!=null&&rects.containsKey(animatedId)&&
      ((collisionTargetId!=null&&rects.containsKey(collisionTargetId))||directTargetIsEnemy!=null);
    final hidden=<String>{if(hasImpact)animatedId!,if(hasImpact&&collisionTargetId!=null)collisionTargetId!};
    return MediaQuery.withClampedTextScaling(maxScaleFactor:1,child:Padding(padding:const EdgeInsets.symmetric(horizontal:6),
      child:Stack(children:[
        Column(children:[
          bar(enemyName,enemyHp,enemyBugs,enemyHand,enemyDeck,enemyDiscard),
          zone(context,enemy,fit,hidden:hidden),const Spacer(),
          SizedBox(height:24,child:Row(children:[
            const Expanded(child:Divider()),const SizedBox(width:6),
            Flexible(flex:5,child:Text(pending==null?status:tr('Mindbug ?','Mindbug?'),maxLines:1,overflow:TextOverflow.ellipsis,
              style:TextStyle(fontSize:11,fontWeight:FontWeight.w800,color:pending==null?AppTheme.accent:const Color(0xFFC6A9EC)))),
            const SizedBox(width:6),const Expanded(child:Divider()),
          ])),
          if(pending!=null)zone(context,[pending!],fit),
          const Spacer(),zone(context,own,fit,hidden:hidden),
          bar(ownName,ownHp,ownBugs,hand.length,ownDeck,ownDiscard),
          if(discardOptions.isNotEmpty)...[
            SizedBox(height:19,child:Center(child:Text(tr('DÉFAUSSE · CIBLES','DISCARD · TARGETS'),style:const TextStyle(fontSize:10,color:AppTheme.muted,fontWeight:FontWeight.bold)))),
            zone(context,discardOptions,fit),
          ],
          SizedBox(height:19,child:Row(children:[
            Text(tr('MAIN','HAND'),style:const TextStyle(fontSize:10,color:AppTheme.muted,fontWeight:FontWeight.bold)),
            const SizedBox(width:5),Text('${hand.length}',style:const TextStyle(fontSize:10,color:AppTheme.muted)),
            const SizedBox(width:6),const Expanded(child:Divider()),
          ])),
          zone(context,hand,fit),
        ]),
        if(hasImpact)Positioned.fill(child:impact(context,rects,areaWidth,c.maxHeight,ownTop+fit.height(own.length)+18.5)),
      ])));
  });
}
