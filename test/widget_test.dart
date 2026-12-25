import 'package:flutter_test/flutter_test.dart';
import 'package:mindbug_training/main.dart';
import 'package:flutter/material.dart';
void main() {
  testWidgets('Accueil et navigation', (tester) async {
    await tester.pumpWidget(const MindbugTrainingApp());
    expect(find.text('Mindbug Training'), findsOneWidget);
    expect(find.text('Composition à confirmer'), findsOneWidget);
    await tester.tap(find.text('Jouer'));
    await tester.pumpAndSettle();
    expect(find.text('Prévu en V0.8'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Mindbug Training'), findsOneWidget);
  });
  testWidgets('Catalogue et rotations distincts', (tester) async {
    await tester.pumpWidget(const MindbugTrainingApp());
    await tester.tap(find.text('Catalogue'));
    await tester.pumpAndSettle();
    expect(find.text('Catalogue global'), findsOneWidget);
    await tester.tap(find.text('Rotations'));
    await tester.pumpAndSettle();
    expect(find.text('Rotations proposées'), findsOneWidget);
  });
  testWidgets('Téléphone étroit', (tester) async {
    tester.view.physicalSize = const Size(360,640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MindbugTrainingApp());
    expect(tester.takeException(), isNull);
  });
}
