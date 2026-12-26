import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindbug_training/ai/model_store.dart';
import 'package:mindbug_training/data/data_store.dart';
import 'package:mindbug_training/data/app_language.dart';
import 'package:mindbug_training/features/battle/training_menu.dart';
import 'package:mindbug_training/features/battle/adaptive_board.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Compact AI settings show real architectures and enforce editable limits',(tester)async{
    tester.view.physicalSize=const Size(360,640);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(()async{
      await DataStore.instance.initialize();
      await ModelStore.instance.initialize();
    });
    AppLanguage.current='fr';
    await tester.pumpWidget(const MaterialApp(home:TrainingMenu()));
    await tester.pumpAndSettle();
    expect(find.text('[582, 32, 1]'),findsOneWidget);
    expect(find.byType(TextFormField),findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('ai-network')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('[582, 128, 64, 32, 1]').last);
    await tester.pumpAndSettle();
    expect(find.text('[582, 128, 64, 32, 1]'),findsOneWidget);
    final depth=find.byKey(const ValueKey('ai-depth')),time=find.byKey(const ValueKey('ai-time'));
    await tester.enterText(depth,'26');
    await tester.enterText(time,'61');
    await tester.pumpAndSettle();
    expect(find.text('De 1 à 25'),findsOneWidget);
    expect(find.text('De 1 à 60'),findsOneWidget);
    await tester.enterText(depth,'25');
    await tester.enterText(time,'60');
    await tester.pumpAndSettle();
    expect(tester.state<FormState>(find.byType(Form)).validate(),isTrue);
    await tester.enterText(depth,'0');
    await tester.enterText(time,'');
    await tester.pumpAndSettle();
    expect(tester.state<FormState>(find.byType(Form)).validate(),isFalse);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-method')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deux joueurs').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-network')),findsNothing);
    expect(find.byType(TextFormField),findsNothing);
    expect(tester.takeException(),isNull);
  });
  test('Portrait board grows cards into spare height while keeping five fixed slots',(){
    final small=BoardFit.calculate(354,380),tall=BoardFit.calculate(354,520);
    expect(small.columns,5);expect(tall.columns,5);
    expect(tall.width,closeTo((354-4*BoardFit.gap)/5,1e-8));
    expect(tall.rowHeight,greaterThan(tall.width*1.53));
    expect(tall.rowHeight,greaterThan(small.rowHeight));
    expect(3*tall.rowHeight+BoardFit.overhead,lessThanOrEqualTo(520.001));
  });
}
