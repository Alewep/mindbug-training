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
  final ValueChanged<CardViewData>? onCard;
  const AdaptiveBattleBoard({super.key,required this.enemy,required this.own,required this.hand,
    required this.enemyHp,required this.ownHp,required this.enemyBugs,required this.ownBugs,
    required this.enemyHand,required this.enemyDeck,required this.ownDeck,
    required this.enemyDiscard,required this.ownDiscard,required this.enemyName,required this.ownName,
    required this.status,this.targets=const{},this.highlight,this.onCard});
  Widget bar(String name,int hp,int bugs,int hand,int deck,int discard)=>SizedBox(height:37,
    child:Row(children:[
      Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(name,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:13),maxLines:1),
        Text('Main $hand · Pioche $deck · Défausse $discard',style:const TextStyle(color:AppTheme.muted,fontSize:10),maxLines:1,overflow:TextOverflow.ellipsis),
      ])),
      const Icon(LucideIcons.heart,size:18,color:Color(0xFFE68585)),const SizedBox(width:4),
      Text('$hp',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18)),const SizedBox(width:12),
      const Icon(LucideIcons.brain,size:18,color:Color(0xFFC6A9EC)),const SizedBox(width:4),
      Text('$bugs',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:18)),const SizedBox(width:4),
    ]));
  Widget zone(List<CardViewData> cards,BoardFit fit)=>SizedBox(height:fit.height(cards.length),
    child:cards.isEmpty?const Center(child:Text('Terrain vide',style:TextStyle(color:AppTheme.muted,fontSize:11))):
      Column(mainAxisSize:MainAxisSize.min,children:[
        for(int i=0;i<fit.rows(cards.length);i++)...[
          if(i>0)const SizedBox(height:BoardFit.gap),
          Row(mainAxisAlignment:MainAxisAlignment.center,children:[
            for(int j=i*fit.columns;j<math.min((i+1)*fit.columns,cards.length);j++)...[
              if(j>i*fit.columns)const SizedBox(width:BoardFit.gap),
              CreatureCard(key:ValueKey(cards[j].id),card:cards[j],width:fit.width,
                selected:highlight==cards[j].id,target:targets.contains(cards[j].id),
                onTap:onCard==null?null:()=>onCard!(cards[j])),
            ],
          ]),
        ],
      ]));
  @override Widget build(BuildContext context)=>LayoutBuilder(builder:(context,c){
    final fit=BoardFit.calculate(math.max(8.0,c.maxWidth-12),c.maxHeight,[enemy.length,own.length,hand.length]);
    return MediaQuery.withClampedTextScaling(maxScaleFactor:1,child:Padding(padding:const EdgeInsets.symmetric(horizontal:6),
      child:Column(children:[
        bar(enemyName,enemyHp,enemyBugs,enemyHand,enemyDeck,enemyDiscard),
        zone(enemy,fit),const Spacer(),
        SizedBox(height:24,child:Row(children:[
          const Expanded(child:Divider()),const SizedBox(width:6),
          Flexible(flex:5,child:Text(status,maxLines:1,overflow:TextOverflow.ellipsis,
            style:const TextStyle(fontSize:11,fontWeight:FontWeight.w800,color:AppTheme.accent))),
          const SizedBox(width:6),const Expanded(child:Divider()),
        ])),
        const Spacer(),zone(own,fit),
        bar(ownName,ownHp,ownBugs,hand.length,ownDeck,ownDiscard),
        SizedBox(height:19,child:Row(children:[
          const Text('MAIN',style:TextStyle(fontSize:10,color:AppTheme.muted,fontWeight:FontWeight.bold)),
          const SizedBox(width:5),Text('${hand.length}',style:const TextStyle(fontSize:10,color:AppTheme.muted)),
          const SizedBox(width:6),const Expanded(child:Divider()),
        ])),
        zone(hand,fit),
      ])));
  });
}
