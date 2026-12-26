import 'dart:convert';
import 'package:flutter/services.dart';
import '../data/game_data.dart';
import 'neural_model.dart';

class ModelStore{
  ModelStore._();
  static final instance=ModelStore._();
  final Map<String,NeuralModel> models={};
  final Map<String,double> accuracy={};
  String? error;
  Future<void> initialize()async{
    models.clear();accuracy.clear();error=null;
    try{
      final manifest=jsonDecode(await rootBundle.loadString('assets/models/manifest.json')) as Map<String,dynamic>;
      if(manifest['schema']!=1)throw const FormatException('Unsupported model manifest');
      for(final entry in manifest['models'] as List){
        final id=entry['id'] as String;
        try{
          if(!{'small','deep'}.contains(id)||entry['games_finished']!=100000)throw const FormatException('Incomplete training');
          final model=NeuralModel(jsonDecode(await rootBundle.loadString('assets/models/eval_$id.json')) as Map<String,dynamic>);
          models[id]=model;accuracy[id]=(entry['test_accuracy'] as num).toDouble();
        }catch(e){error='$id: $e';}
      }
    }catch(e){error='$e';}
  }
  Map<String,NeuralModel> compatible(GameData? data,RotationDefinition? rotation){
    if(data==null||rotation==null)return {};
    return {for(final e in models.entries)if(e.value.compatible(data.revision,rotation.id,rotation.revision,rotation.copies))e.key:e.value};
  }
}
