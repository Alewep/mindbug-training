import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindbug_training/data/app_language.dart';
import 'package:mindbug_training/data/data_store.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/main.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data,old;
  late Map<String,String> aliases;
  setUpAll(()async{
    data=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),
      [await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
    old=GameData.parse(await rootBundle.loadString('data/snapshots/v3.json'));
    final raw=jsonDecode(await rootBundle.loadString('data/cards/legacy_ids.json')) as Map;
    aliases=Map<String,String>.from(raw['ids'] as Map);
  });
  tearDown(()=>AppLanguage.current='fr');
  test('All 32 IDs migrated without altering mechanics or quantities',(){
    expect(data.cards.length,32);expect(aliases.length,32);
    expect(aliases.values.toSet().length,32);
    final r=data.rotations['online_capture']!,previous=old.rotations['online_capture']!;
    expect(r.total,46);expect(r.complete,isFalse);
    for(final entry in aliases.entries){
      final c=data.cards[entry.value]!,o=old.cards[entry.key]!;
      expect(c.power,o.power);expect(c.keywords,o.keywords);expect(c.octonite,o.octonite);
      expect(c.mechanic,o.mechanic);expect(c.nameFor('fr'),o.name);
      expect(c.names['en'],isNotEmpty);expect(c.effects.containsKey('en'),isTrue);
      expect(r.copies[c.id],previous.copies[o.id]);expect(Game.supports(c),isTrue);
    }
    expect(GameData.parse(data.raw).cards.keys,data.cards.keys);
  });
  test('Language changes text but not position identity or legal actions',(){
    final c=data.cards['seed_ninja']!;
    final g=Game.position(data.cards,[Side()..board.add(Unit('n',c,tokens:1)),Side()..board.add(Unit('o',data.cards['octopus']!))]);
    final before=g.key,legal=g.legal();
    expect(c.name,'Ninja Shurigraine');
    AppLanguage.current='en';
    expect(c.name,'Seed Ninja');expect(c.effect,contains('Sneaky'));
    expect(g.key,before);expect(g.legal(),legal);expect(g.label(legal.first),contains('Attack'));
    expect(g.after(const Move('attack','n')).board('n')!.tokens,0);
  });
  testWidgets('Switch UI to English and save preference',(tester)async{
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {await DataStore.instance.initialize();});
    await tester.pumpWidget(const MindbugTrainingApp());
    await tester.pumpAndSettle();
    expect(find.text('Accueil'),findsOneWidget);
    await tester.tap(find.byTooltip('Langue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Home'),findsOneWidget);
    expect(find.text('Play'),findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('app_language'),'en');
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Global catalog'),findsOneWidget);
    await DataStore.instance.setLanguage('fr');
    await tester.pumpAndSettle();
  });
}
