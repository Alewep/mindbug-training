import 'dart:convert';
import 'dart:io';
/// Single source of truth for new lab runs. Historical runs are immutable.
class LabProtocol {
  final Map<String,dynamic> raw;
  LabProtocol._(this.raw);
  factory LabProtocol.load([String version='lab-v2']){
    final j=jsonDecode(File(version=='lab-v3'?'lab/protocol-v3.json':'lab/protocol.json').readAsStringSync()) as Map<String,dynamic>;
    if(j['version']!=version||!['lab-v2','lab-v3'].contains(version))throw StateError('Unknown protocol');
    return LabProtocol._(j);
  }
  Map<String,dynamic> get data=>Map<String,dynamic>.from(raw['data'] as Map);
  Map<String,dynamic> get generation=>Map<String,dynamic>.from(raw['generation'] as Map);
  Map<String,dynamic> get evaluation=>Map<String,dynamic>.from(raw['evaluation'] as Map);
  Map<String,dynamic> get search=>Map<String,dynamic>.from(raw['search'] as Map);
  Map<String,dynamic> mode(String name)=>Map<String,dynamic>.from(evaluation['modes'][name] as Map);
  String split(int id,int total)=>id<total*2/3?'train':id<total*5/6?'validation':'test';
}
