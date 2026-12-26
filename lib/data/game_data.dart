import 'dart:convert';
import 'app_language.dart';
import '../shared/cards/card_view_data.dart';

class CardDefinition {
  final String id, status;
  final String _name, _effect;
  final Map<String,String> names, effects;
  String get name=>names[AppLanguage.current]??names['fr']??_name;
  String get effect=>effects[AppLanguage.current]??effects['fr']??_effect;
  String nameFor(String language)=>names[language]??names['fr']??_name;
  String effectFor(String language)=>effects[language]??effects['fr']??_effect;
  final int power, octonite, revision;
  final String? mechanic, extension, englishNameStatus;
  final Set<CardKeyword> keywords;
  const CardDefinition({required this.id, required String name, required this.power,
    required String effect, required this.status, required this.octonite,
    required this.revision, required this.mechanic, required this.extension, required this.keywords,
    this.names=const{},this.effects=const{},this.englishNameStatus}):_name=name,_effect=effect;
  factory CardDefinition.fromJson(Map<String,dynamic> j) {
    final id = j['id'] as String;
    final names=Map<String,String>.unmodifiable(Map<String,String>.from(j['names'] as Map? ?? const {}));
    final effects=Map<String,String>.unmodifiable(Map<String,String>.from(j['effects'] as Map? ?? const {}));
    final name = names['fr']??(j['name'] as String);
    if(names.isNotEmpty&&(names['en']?.trim().isNotEmpty!=true||!effects.containsKey('fr')||!effects.containsKey('en')))throw const FormatException('Incomplete translations');
    final power = j['power'] as int;
    final octonite = j['octonite'] as int;
    final revision = j['revision'] as int;
    if (!RegExp(r'^[a-z0-9_]+$').hasMatch(id) || name.trim().isEmpty ||
        power < 0 || power > 100 || octonite < 0 || octonite > 20 || revision < 1) {
      throw const FormatException('Carte invalide');
    }
    final k = (j['keywords'] as List).map((v) => CardKeyword.values.byName(v as String)).toSet();
    return CardDefinition(id:id,name:name,power:power,octonite:octonite,revision:revision,
      effect:effects['fr']??(j['effect'] as String),names:names,effects:effects,status:j['status'] as String, mechanic:j['mechanic'] as String?,
      extension:j['extension'] as String?,englishNameStatus:j['english_name_status'] as String?,keywords:Set.unmodifiable(k));
  }
  CardViewData view({String? instanceId}) => CardViewData(id:instanceId??id,name:name,
    basePower:power,octonite:octonite,keywords:keywords,effect:effect);
}
class RotationDefinition {
  final String id,type,_name;
  final Map<String,String> names;
  String get name=>names[AppLanguage.current]??names['fr']??_name;
  final int revision;
  final bool complete;
  final Map<String,int> copies;
  const RotationDefinition({required this.id,required String name,required this.type,
    required this.revision,required this.complete,required this.copies,this.names=const{}}):_name=name;
  factory RotationDefinition.fromJson(Map<String,dynamic> j,Map<String,CardDefinition> cards) {
    final copies = <String,int>{};
    for(final item in j['cards'] as List) {
      final id=item['id'] as String, n=item['copies'] as int;
      if(!cards.containsKey(id)||copies.containsKey(id)||n<1||n>20) {
        throw FormatException('Référence ou quantité invalide : $id');
      }
      copies[id]=n;
    }
    final names=Map<String,String>.unmodifiable(Map<String,String>.from(j['names'] as Map? ?? const {}));
    final id=j['id'] as String, name=names['fr']??(j['name'] as String), revision=j['revision'] as int;
    if(id.isEmpty||name.isEmpty||revision<1||copies.isEmpty) throw const FormatException('Rotation invalide');
    return RotationDefinition(id:id,name:name,names:names,type:j['type'] as String,revision:revision,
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
  /// Canonical catalog and rotations are separate; the combined JSON is only a cache/export format.
  factory GameData.fromParts(String catalogRaw,List<String> rotationRaws,{required int revision}){
    final catalog=jsonDecode(catalogRaw) as Map<String,dynamic>;
    final rotations=rotationRaws.map((raw)=>jsonDecode(raw) as Map<String,dynamic>).toList();
    if(catalog['schema']!=1||catalog['revision']!=revision||
      rotations.any((r)=>r['schema']!=1||r['revision']!=revision))throw const FormatException('Inconsistent data revisions');
    return GameData.parse(jsonEncode({'schema':1,'revision':revision,'cards':catalog['cards'],'rotations':rotations}));
  }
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
