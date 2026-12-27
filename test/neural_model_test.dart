import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindbug_training/data/game_data.dart';
import 'package:mindbug_training/engine/game_engine.dart';
import 'package:mindbug_training/ai/neural_features.dart';
import 'package:mindbug_training/ai/neural_model.dart';
import 'package:mindbug_training/ai/search.dart';
import 'package:mindbug_training/ai/model_store.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  late GameData data;
  late Game game;
  late Map<String,dynamic> fixture;
  setUpAll(()async{
    data=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),
      [await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
    game=Game.start(data,data.rotations['online_capture']!,trainingSubset:true,seed:123);
    final tokens=data.cards.keys.toList()..sort();
    final dim=statNames.length+neuralPhases.length+17*tokens.length;
    // Synthetic unit-test weights only; never included in the app assets.
    fixture={'schema':3,'rules_version':neuralRulesVersion,'data_revision':4,
      'rotation_id':game.rotationId,'rotation_revision':game.rotationRevision,'pool':game.pool,
      'tokens':tokens,'phases':neuralPhases,'stat_names':statNames,'stat_scale':neuralStatScale,
      'zones':['hand','ownDiscard','oppDiscard','pending','source','ownBoard','oppBoard'],
      'activation':'relu_sigmoid','architecture':[dim,2,1],
      'weights':[List.generate(dim,(i)=>[i==0?1.0:0.0,0.0]),[[0.0,0.0]],[[1.0],[0.0]],[[0.0]]]};
  });
  test('Shared encoder uses 582 features and no real hidden identities',(){
    expect(fixture['architecture'][0],582);
    final swapped=game.clone();
    final h=swapped.sides[1].hand,d=swapped.sides[0].deck;
    final x=h.first;h[0]=d.first;d[0]=x;
    final y=swapped.unused.first;swapped.unused[0]=d.first;d[0]=y;
    expect(jsonEncode(encode(swapped,0)),jsonEncode(encode(game,0)));
    final stats=encode(game,0)['stats'] as List;
    expect(stats[16],26);expect(stats[17],41);
    final model=NeuralModel(fixture);
    expect(model.compatibleGame(game),isTrue);
    expect(model.score(game,0),closeTo(2/(1+exp(-1))-1,1e-10));
    expect(model.score(game,0),model.score(swapped,0));
    expect(()=>NeuralModel({...fixture,'schema':2}),throwsStateError);
    expect(model.compatible(3,game.rotationId,game.rotationRevision,game.pool),isFalse);
  });
  test('Neural greedy, sampled minimax and ISMCTS return legal actions',(){
    final model=NeuralModel(fixture);
    final observation=GameObservation.fromGame(game,game.actor);
    for(final d in [1,2]){
      final result=search(SearchRequest.hidden(observation,player:game.actor,depth:d,millis:1000,model:model,sampled:true));
      expect(game.legal(),contains(result.move));
      expect(result.depth,d);
    }
    final result=search(SearchRequest.hidden(observation,player:game.actor,depth:2,millis:100,model:model));
    expect(game.legal(),contains(result.move));
    expect(search(SearchRequest.full(game,player:game.actor,depth:2,millis:1000,model:model)).move,isIn(game.legal()));
  });
  test('Null time budget works for every search and analysis mode',(){
    final model=NeuralModel(fixture);
    final obs=GameObservation.fromGame(game,game.actor);
    for(final q in [false,true]){
      for(final req in [
        SearchRequest.full(game,player:game.actor,depth:2,millis:null,model:model,quiescence:q),
        SearchRequest.hidden(obs,player:game.actor,depth:2,millis:null,model:model,sampled:true,quiescence:q),
        SearchRequest.hidden(obs,player:game.actor,depth:2,millis:null,model:model,quiescence:q),
      ]){
        expect(game.legal(),contains(search(req).move));
      }
      final analysis=analyzePosition(AnalysisRequest(obs,model:model,depth:2,millis:null,worlds:2,quiescence:q));
      expect(analysis.depth,2);
    }
  });
  test('Leaf ISMCTS stays within nominal horizon and is seed-reproducible',(){
    final model=NeuralModel(fixture);
    final obs=GameObservation.fromGame(game,game.actor);
    final req=SearchRequest.hidden(obs,player:game.actor,depth:2,millis:null,seed:1234,model:model,quiescence:false);
    final a=leafIsmcts(req,maxIterations:32);
    final b=leafIsmcts(req,maxIterations:32);
    expect(a.iterations,32);
    expect(a.result.depth,inInclusiveRange(1,2));
    expect(a.depthSum,inInclusiveRange(32,64));
    expect(a.result.nodes,a.depthSum);
    expect(a.result.quiescenceNodes,0);
    expect(game.legal(),contains(a.result.move));
    expect(a.result.move,b.result.move);
    expect(a.result.score,b.result.score);
    expect(a.result.nodes,b.result.nodes);
    expect(a.depthSum,b.depthSum);
  });
  test('Bundled model manifest loads all published trained networks',()async{
    final manifest=jsonDecode(await rootBundle.loadString('assets/models/manifest.json')) as Map<String,dynamic>;
    final entries=manifest['models'] as List;
    await ModelStore.instance.initialize();
    expect(ModelStore.instance.error,isNull);
    final models=ModelStore.instance.compatible(data,data.rotations['online_capture']);
    expect(models.length,entries.length);
    for(final model in models.values){
      expect(model.compatibleGame(game),isTrue);
      expect(model.score(game,game.actor).isFinite,isTrue);
      expect(game.legal(),contains(search(SearchRequest.hidden(GameObservation.fromGame(game,game.actor),
        player:game.actor,depth:1,millis:1000,model:model,sampled:true)).move));
    }
  });
}
