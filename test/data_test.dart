import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:mindbug_training/data/game_data.dart';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Catalogue et références uniques',()async{
    final raw=await rootBundle.loadString('data/snapshots/v1.json');
    final d=GameData.parse(raw);
    expect(d.cards.length,32);
    expect(d.rotations.values.first.complete,isFalse);
    expect(d.rotations.values.first.copies.keys.every(d.cards.containsKey),isTrue);
    final j=jsonDecode(raw);
    j['rotations'][0]['cards'].add({'id':'unknown','copies':1});
    expect(()=>GameData.parse(jsonEncode(j)),throwsFormatException);
  });
}
