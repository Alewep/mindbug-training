import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/search.dart';
import 'package:mindbug_training/features/battle/game_page.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  setUpAll(()async{data=GameData.parse(await rootBundle.loadString('data/snapshots/v1.json'));});
  testWidgets('Mindbug sans dialogue et retour au joueur actif', (tester) async{
    tester.view.physicalSize=const Size(360,640);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final a=Side()..hand.addAll([Unit('a',data.cards['vannihile']!),Unit('b',data.cards['chou']!)]);
    final b=Side();
    final g=Game.position(data.cards,[a,b]);
    await tester.pumpWidget(MaterialApp(home:GamePage(game:g,mode:AiMode.local,depth:3)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('a')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('confirm-play')));
    await tester.pump();
    expect(find.byType(AlertDialog),findsNothing);
    await tester.pump(const Duration(seconds:1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('a')),findsOneWidget);
    expect(find.text('Mindbug !'),findsOneWidget);
    expect(find.text('Laisser jouer'),findsOneWidget);
    await tester.tap(find.text('Mindbug !'));
    await tester.pump();
    expect(find.byType(AlertDialog),findsNothing);
    await tester.pump(const Duration(seconds:1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('a')),findsOneWidget);
    expect(find.text('Sélectionne une carte'),findsOneWidget);
    expect(find.byType(Scrollable),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
