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
  static BoardFit calculate(double availableWidth,double availableHeight,List<int> counts){
    final maxW=math.min(138.0,availableWidth);
    for(double w=maxW;w>=8;w-=1){
      final cols=math.max(1,((availableWidth+gap)/(w+gap)).floor());
      final f=BoardFit(w,cols);
      if(overhead+counts.fold<double>(0,(s,n)=>s+f.height(n))<=availableHeight)return f;
    }
    return BoardFit(math.min(8.0,availableWidth),math.max(1,((availableWidth+gap)/12).floor()));
  }
}
class AdaptiveBattleBoard extends StatelessWidget {
  final List<CardViewData> enemy,own,hand;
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
    required this.status,this.targets=const{},this.highlight,this.onCard,this.animatedId,this.animationKind,this.animationSerial=0,this.animationColor=AppTheme.accent});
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
  Widget animatedCard(BuildContext context,CardViewData card,double width){
    final child=CreatureCard(key:ValueKey(card.id),card:card,width:width,
      selected:highlight==card.id,target:targets.contains(card.id),
      onTap:onCard==null?null:()=>onCard!(card));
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
        final fade=destroyed?1-t*.88:1.0;
        return Opacity(opacity:fade,child:Transform.translate(
          offset:Offset(strike?math.sin(t*math.pi*4)*3:0,strike?-5*pulse:0),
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
  Widget zone(BuildContext context,List<CardViewData> cards,BoardFit fit)=>SizedBox(height:fit.height(cards.length),
    child:cards.isEmpty?Center(child:Text(tr('Terrain vide','Empty board'),style:const TextStyle(color:AppTheme.muted,fontSize:11))):
      Column(mainAxisSize:MainAxisSize.min,children:[
        for(int i=0;i<fit.rows(cards.length);i++)...[
          if(i>0)const SizedBox(height:BoardFit.gap),
          Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            for(int j=i*fit.columns;j<math.min((i+1)*fit.columns,cards.length);j++)...[
              if(j>i*fit.columns)const SizedBox(width:BoardFit.gap),
              animatedCard(context,cards[j],fit.width),
            ],
          ]),
        ],
      ]));
  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,c){
    final fit=BoardFit.calculate(math.max(8.0,c.maxWidth-12),c.maxHeight,[enemy.length,own.length,hand.length]);
    return MediaQuery.withClampedTextScaling(maxScaleFactor:1,child:Padding(padding:const EdgeInsets.symmetric(horizontal:6),
      child:Column(children:[
        bar(enemyName,enemyHp,enemyBugs,enemyHand,enemyDeck,enemyDiscard),
        zone(context,enemy,fit),const Spacer(),
        SizedBox(height:24,child:Row(children:[
          const Expanded(child:Divider()),const SizedBox(width:6),
          Flexible(flex:5,child:Text(status,maxLines:1,overflow:TextOverflow.ellipsis,
            style:const TextStyle(fontSize:11,fontWeight:FontWeight.w800,color:AppTheme.accent))),
          const SizedBox(width:6),const Expanded(child:Divider()),
        ])),
        const Spacer(),zone(context,own,fit),
        bar(ownName,ownHp,ownBugs,hand.length,ownDeck,ownDiscard),
        SizedBox(height:19,child:Row(children:[
          Text(tr('MAIN','HAND'),style:const TextStyle(fontSize:10,color:AppTheme.muted,fontWeight:FontWeight.bold)),
          const SizedBox(width:5),Text('${hand.length}',style:const TextStyle(fontSize:10,color:AppTheme.muted)),
          const SizedBox(width:6),const Expanded(child:Divider()),
        ])),
        zone(context,hand,fit),
      ])));
  });
}
