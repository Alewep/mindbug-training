import 'dart:convert';
import 'package:flutter/services.dart';
import '../data/game_data.dart';
import 'neural_model.dart';
import 'search.dart' show AiMode;

class ModelStore{
  ModelStore._();
  static final instance=ModelStore._();
  final Map<String,NeuralModel> models={};
  final Map<String,double> accuracy={};
  static const labels={'small':'MLP-S-G1','deep':'MLP-L-G1','mlp-g2-s':'MLP-S-G2','mlp-g2-l':'MLP-L-G2'};
  static String algorithm(AiMode mode)=>switch(mode){AiMode.sampled=>'MINIMAX',AiMode.minimax=>'MINIMAX-FULL',AiMode.hidden=>'UCT',AiMode.random=>'RANDOM',AiMode.local=>'LOCAL'};
  static String agentLabel(AiMode mode,String id,int depth)=>'${algorithm(mode)}-${id=="heuristic"?"H-G0":labels[id]??id}-P$depth';
  static String label(String id)=>id=='heuristic'?'H-G0':'MINIMAX-${labels[id]??id}-P${trainingDepth(id)}';
  // Frozen tournament 52107079277, artifact 17978840509. Scores are
  // sampled minimax, two worlds, random=0, observed V4 pool only.
  // P5+Q is descriptive (47 incomplete searches), not strict fixed depth.
  static const preferredId='mlp-g2-s';
  static const _generation={'small':1,'deep':1,'mlp-g2-s':2,'mlp-g2-l':2};
  static int trainingDepth(String id)=>(_generation[id]??0)>=2?5:2;
  static bool trainingQ(String id)=>(_generation[id]??0)>=2;
  static const _ratings=<String,List<double>>{
    'heuristic':[322.99,542.60,704.50,743.04],
    'small':[667.54,812.59,916.60,981.43],
    'deep':[681.49,818.84,927.48,965.72],
    'mlp-g2-s':[641.05,902.03,1080.11,1188.79],
    'mlp-g2-l':[668.31,927.03,1098.09,1178.90],
  };
  static double? elo(String id,int depth,bool q){
    if(depth!=1&&depth!=5)return null;
    return _ratings[id]?[(depth==1?0:2)+(q?1:0)];
  }
  static List<String> orderedIds(Iterable<String> available){
    final ids=available.where(labels.containsKey).toList();
    ids.sort((a,b){
      final gen=_generation[b]!.compareTo(_generation[a]!);
      if(gen!=0)return gen;
      return (elo(b,5,trainingQ(b))??double.negativeInfinity)
        .compareTo(elo(a,5,trainingQ(a))??double.negativeInfinity);
    });
    return [...ids,'heuristic'];
  }
  static String preferred(Iterable<String> available)=>orderedIds(available).first;
  static bool ratedRotation(GameData? data,RotationDefinition? rotation){
    if(data==null||rotation==null||data.revision!=4||rotation.id!='online_capture'||rotation.revision!=4)return false;
    return instance.models.values.any((m)=>m.compatible(data.revision,rotation.id,rotation.revision,rotation.copies));
  }
  String? error;
  Future<void> initialize()async{
    models.clear();accuracy.clear();error=null;
    try{
      final manifest=jsonDecode(await rootBundle.loadString('assets/models/manifest.json')) as Map<String,dynamic>;
      if(manifest['schema']!=1)throw const FormatException('Unsupported model manifest');
      for(final entry in manifest['models'] as List){
        final id=entry['id'] as String;
        try{
          if(!labels.containsKey(id)||entry['games_finished']!=100000)throw const FormatException('Incomplete training');
          final model=NeuralModel(jsonDecode(await rootBundle.loadString('assets/models/eval_$id.json')) as Map<String,dynamic>);
          if(model.arch.join(',')!=(id=='small'||id=='mlp-g2-s'?'582,32,1':'582,128,64,32,1'))throw const FormatException('Architecture mismatch');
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
