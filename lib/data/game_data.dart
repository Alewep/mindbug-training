import 'dart:convert';
import '../shared/cards/card_view_data.dart';

class CardDefinition {
  final String id, name, effect, status;
  final int power, octonite, revision;
  final String? mechanic, extension;
  final Set<CardKeyword> keywords;
  const CardDefinition({required this.id, required this.name, required this.power,
    required this.effect, required this.status, required this.octonite,
    required this.revision, required this.mechanic, required this.extension, required this.keywords});
  factory CardDefinition.fromJson(Map<String,dynamic> j) {
    final id = j['id'] as String;
    final name = j['name'] as String;
    final power = j['power'] as int;
    final octonite = j['octonite'] as int;
    final revision = j['revision'] as int;
    if (!RegExp(r'^[a-z0-9_]+$').hasMatch(id) || name.trim().isEmpty ||
        power < 0 || power > 100 || octonite < 0 || octonite > 20 || revision < 1) {
      throw const FormatException('Carte invalide');
    }
    final k = (j['keywords'] as List).map((v) => CardKeyword.values.byName(v as String)).toSet();
    return CardDefinition(id:id,name:name,power:power,octonite:octonite,revision:revision,
      effect:j['effect'] as String,status:j['status'] as String, mechanic:j['mechanic'] as String?,
      extension:j['extension'] as String?,keywords:Set.unmodifiable(k));
  }
  CardViewData view({String? instanceId}) => CardViewData(id:instanceId??id,name:name,
    basePower:power,octonite:octonite,keywords:keywords,effect:effect);
}
class RotationDefinition {
  final String id,name,type;
  final int revision;
  final bool complete;
  final Map<String,int> copies;
  const RotationDefinition({required this.id,required this.name,required this.type,
    required this.revision,required this.complete,required this.copies});
  factory RotationDefinition.fromJson(Map<String,dynamic> j,Map<String,CardDefinition> cards) {
    final copies = <String,int>{};
    for(final item in j['cards'] as List) {
      final id=item['id'] as String, n=item['copies'] as int;
      if(!cards.containsKey(id)||copies.containsKey(id)||n<1||n>20) {
        throw FormatException('Référence ou quantité invalide : $id');
      }
      copies[id]=n;
    }
    final id=j['id'] as String, name=j['name'] as String, revision=j['revision'] as int;
    if(id.isEmpty||name.isEmpty||revision<1||copies.isEmpty) throw const FormatException('Rotation invalide');
    return RotationDefinition(id:id,name:name,type:j['type'] as String,revision:revision,
      complete:j['complete'] as bool,copies:Map.unmodifiable(copies));
  }
  int get total => copies.values.fold(0,(a,b)=>a+b);
}
class GameData {
  final int revision;
  final Map<String,CardDefinition> cards;
  final Map<String,RotationDefinition> rotations;
  final String raw;
  const GameData._(this.revision,this.cards,this.rotations,this.raw);
  factory GameData.parse(String raw) {
    final j=jsonDecode(raw) as Map<String,dynamic>;
    if(j['schema']!=1||j['revision'] is! int||(j['revision'] as int)<1) {
      throw const FormatException('Version de données incompatible');
    }
    final cards=<String,CardDefinition>{};
    for(final v in j['cards'] as List) {
      final c=CardDefinition.fromJson(Map<String,dynamic>.from(v as Map));
      if(cards.containsKey(c.id)) throw FormatException('Carte dupliquée : ${c.id}');
      cards[c.id]=c;
    }
    final rotations=<String,RotationDefinition>{};
    for(final v in j['rotations'] as List) {
      final r=RotationDefinition.fromJson(Map<String,dynamic>.from(v as Map),cards);
      if(rotations.containsKey(r.id)) throw FormatException('Rotation dupliquée : ${r.id}');
      rotations[r.id]=r;
    }
    if(cards.isEmpty||rotations.isEmpty) throw const FormatException('Catalogue ou rotations vides');
    return GameData._(j['revision'] as int,Map.unmodifiable(cards),Map.unmodifiable(rotations),raw);
  }
}
