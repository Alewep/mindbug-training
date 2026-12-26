import '../../data/app_language.dart';
import 'package:flutter/material.dart';
import '../../data/data_store.dart';
import '../../data/game_data.dart';
import '../../engine/game_engine.dart';
import '../../shared/cards/creature_card.dart';
import '../../shared/cards/card_view_data.dart';
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override State<CatalogPage> createState()=>_CatalogPageState();
}
class _CatalogPageState extends State<CatalogPage>{
  String query=''; CardKeyword? keyword;
  final store=DataStore.instance;
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){
    final all=store.data?.cards.values??const <CardDefinition>[];
    final cards=all.where((c)=>((c.nameFor('fr').toLowerCase().contains(query.toLowerCase())||c.nameFor('en').toLowerCase().contains(query.toLowerCase())))&&
      (keyword==null||c.keywords.contains(keyword))).toList()..sort((a,b)=>a.name.compareTo(b.name));
    return Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:Column(children:[
        Text(tr('Catalogue global · ${all.length} cartes connues','Global catalog · ${all.length} known cards')),
        TextField(decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:tr('Rechercher une carte','Search cards')),
          onChanged:(v)=>setState(()=>query=v)),
        DropdownButton<CardKeyword?>(value:keyword,isExpanded:true,
          items:[DropdownMenuItem(value:null,child:Text(tr('Toutes les capacités','All keywords'))),
          for(final k in CardKeyword.values) DropdownMenuItem(value:k,child:Text(AppLanguage.keyword(k.name)))],
          onChanged:(v)=>setState(()=>keyword=v)),
      ])),
      if(store.busy)const LinearProgressIndicator(),
      Expanded(child:ListView.builder(itemCount:cards.length,itemBuilder:(context,i){
        final c=cards[i];
        return ListTile(leading:CircleAvatar(child:Text('${c.power}')),title:Text(c.name),
          subtitle:Text(Game.supports(c)?tr('Implémentée · expérimentale','Implemented · experimental'):tr('Connue · non jouable','Known · not playable')),
          trailing:const Icon(Icons.chevron_right),
          onTap:()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,builder:(context)=>
            SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.all(20),child:Column(
              mainAxisSize:MainAxisSize.min,children:[
                CreatureCard(card:c.view(),density:CardDensity.comfort),const SizedBox(height:12),
                Text(c.name,style:Theme.of(context).textTheme.titleLarge),
                Text(c.effect.isEmpty?tr('Aucun effet textuel','No ability text'):c.effect),
                Text(tr('Extension : ${c.extension??"à confirmer"} · Révision ${c.revision}','Set: ${c.extension??"unconfirmed"} · Revision ${c.revision}')),
                Text(tr('Données issues des captures, à vérifier.','Data from screenshots, pending verification.')),
                if(AppLanguage.english&&c.englishNameStatus!=null&&c.englishNameStatus!='official')const Text('English name provisional; official spelling not verified.'),
              ])))));
      })),
    ]);
  });
}
