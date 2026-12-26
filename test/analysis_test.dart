import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/data/data_store.dart';
import 'package:mindbug_training/data/app_language.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/neural_model.dart';
import 'package:mindbug_training/ai/model_store.dart';
import 'package:mindbug_training/ai/search.dart';
import 'package:mindbug_training/features/battle/training_menu.dart';
import 'package:mindbug_training/features/battle/game_page.dart';
import 'package:mindbug_training/features/analysis/review_page.dart';
import 'package:mindbug_training/features/analysis/move_quality.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  late NeuralModel model;
  setUpAll(()async{
    data=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),
      [await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
    model=NeuralModel(jsonDecode(await rootBundle.loadString('assets/models/eval_small.json')) as Map<String,dynamic>);
  });
  setUp(()=>AppLanguage.current='fr');
  Game start(){
    for(int seed=131;seed<231;seed++){
      final g=Game.start(data,data.rotations['online_capture']!,seed:seed,trainingSubset:true);
      if(g.actor==0)return g;
    }
    throw StateError('No player-first fixture');
  }
  test('All legal actions compared at same completed depth, no hidden identities',(){
    final g=start(),p=g.actor;
    final original=g.key,obs=GameObservation.fromGame(g,p);
    final a=analyzePosition(AnalysisRequest(obs,model:model,depth:2,millis:10000,seed:42,quiescence:false));
    expect(a.depth,2);expect(a.actions.map((e)=>e.move).toSet(),g.legal().toSet());
    expect(a.baselinePercent,inInclusiveRange(0,100));
    expect(a.actions.every((e)=>e.percent>=0&&e.percent<=100),isTrue);
    final rng=Random(42),worlds=List.generate(4,(_)=>obs.sample(rng));
    for(final e in a.actions){
      final scores=worlds.map((w){
        final next=w.after(e.move);
        if(next.winner>=0||next.legal().isEmpty)return model.score(next,p);
        final values=next.legal().map((m)=>model.score(next.after(m),p));
        return next.actor==p?values.reduce(max):values.reduce(min);
      });
      expect(e.score,closeTo(scores.reduce((a,b)=>a+b)/4,1e-10));
    }
    final swapped=g.clone(),h=swapped.sides[1-p].hand,d=swapped.sides[p].deck;
    final x=h.first;h[0]=d.first;d[0]=x;
    final b=analyzePosition(AnalysisRequest(GameObservation.fromGame(swapped,p),model:model,depth:2,millis:10000,seed:42,quiescence:false));
    expect(b.actions.map((e)=>e.move),a.actions.map((e)=>e.move));
    for(final e in a.actions){expect(b.forMove(e.move)!.score,closeTo(e.score,1e-10));}
    expect(g.key,original);
  });
  test('Tight time budget still reports all actions at a common horizon',(){
    final g=start();
    final a=analyzePosition(AnalysisRequest(GameObservation.fromGame(g,g.actor),model:model,depth:25,millis:0,quiescence:false));
    expect(a.depth,1);expect(a.actions.length,g.legal().length);
  });
  testWidgets('Analysis switch exists only at game setup and is off initially',(tester)async{
    SharedPreferences.setMockInitialValues({});
    DataStore.instance.data=data;
    DataStore.instance.selectedId='online_capture';
    ModelStore.instance.models['small']=model;
    tester.view.physicalSize=const Size(400,800);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home:TrainingMenu()));
    await tester.pumpAndSettle();
    final toggle=find.byKey(const ValueKey('analysis-toggle'));
    expect(toggle,findsOneWidget);
    expect(tester.widget<SwitchListTile>(toggle).value,isFalse);
    await tester.ensureVisible(toggle);await tester.tap(toggle);await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value,isTrue);
    await tester.ensureVisible(find.byKey(const ValueKey('start-training')));
    await tester.tap(find.byKey(const ValueKey('start-training')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds:400));
    await tester.pump();
    expect(find.byType(GamePage),findsOneWidget);
    expect(tester.widget<GamePage>(find.byType(GamePage)).coaching,isTrue);
    expect(toggle,findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets('Finished AI game proposes review even without coaching',(tester)async{
    final g=start();
    // Public terminal state, no search required.
    g.winner=0;
    await tester.pumpWidget(MaterialApp(home:GamePage(game:g,mode:AiMode.sampled,depth:2,model:model)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('review-game')),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('review-game')));await tester.pumpAndSettle();
    expect(find.text('Revue de partie'),findsOneWidget);
    expect(find.text('Aucun choix non forcé à analyser.'),findsOneWidget);
  });
  test('Move grades distinguish near-best, mistakes, blunders and deep tactical discoveries',(){
    const best=Move('play','a'),other=Move('play','b');
    PositionAnalysis result(double loss,{int depth=3,bool neural=true,bool hiddenDiscovery=false})=>PositionAnalysis([
      ActionEstimate(best,.6,shallowScore:hiddenDiscovery ? .1 : .6),
      ActionEstimate(other,.6-loss/50,shallowScore:.4),
    ],.2,depth,100,4,10,neural);
    expect(classifyMove(result(0),best),MoveQuality.best);
    expect(classifyMove(result(.4),other),MoveQuality.best);
    expect(classifyMove(result(2),other),MoveQuality.good);
    expect(classifyMove(result(6),other),MoveQuality.mistake);
    expect(classifyMove(result(21),other),MoveQuality.blunder);
    expect(classifyMove(result(15,hiddenDiscovery:true),best),MoveQuality.brilliant);
    expect(classifyMove(result(15,hiddenDiscovery:true,depth:1),best),MoveQuality.best);
    expect(classifyMove(result(15,hiddenDiscovery:true,neural:false),best),MoveQuality.best);
    expect(classifyMove(null,best),isNull);
  });
  testWidgets('Review opens the original position and all scored actions',(tester)async{
    final g=start();
    expect(g.actor,0);
    final a=analyzePosition(AnalysisRequest(GameObservation.fromGame(g,g.actor),model:model,depth:1,millis:10000));
    final d=ReviewDecision(g,a.best.move,analysis:a);
    await tester.pumpWidget(MaterialApp(home:ReviewPage(decisions:[d,ReviewDecision(g,a.actions.last.move,analysis:a)],model:model,winner:1)));
    await tester.pumpAndSettle();
    expect(find.text('2/2 décisions analysées'),findsOneWidget);
    expect(d.loss,0);
    await tester.ensureVisible(find.byKey(const ValueKey('start-review')));
    await tester.tap(find.byKey(const ValueKey('start-review')));await tester.pumpAndSettle();
    expect(find.text('Tour ${d.turn}'),findsOneWidget);
    expect(find.text('Coup joué'),findsOneWidget);
    expect(find.text('1 / 2'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('review-next')));await tester.pumpAndSettle();
    expect(find.text('2 / 2'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('review-prev')));await tester.pumpAndSettle();
    expect(find.text('1 / 2'),findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('review-alternatives')));
    await tester.tap(find.byKey(const ValueKey('review-alternatives')));await tester.pumpAndSettle();
    expect(find.text('Actions possibles'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
