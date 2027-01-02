import 'dart:convert';
import 'dart:io';
class GenerationConfig {
  final String key;
  final Map<String,dynamic> raw;
  GenerationConfig._(this.key,this.raw);
  factory GenerationConfig.load(String key){
    if(!RegExp(r'^(minimax|ismcts)/g[1-9][0-9]*$').hasMatch(key))throw ArgumentError('Invalid generation');
    return GenerationConfig._(key,Map<String,dynamic>.from(jsonDecode(File('lab/generations/$key.json').readAsStringSync()) as Map));
  }
  String get teacherPath=>(raw['teacher_weights_path']??raw['teacher']['weights']) as String;
  String get backend=>raw['backend'] as String;
  List<(String,String)> get matches=>[for(final pair in raw['required_matches'] as List)(pair[0] as String,pair[1] as String)];
}
