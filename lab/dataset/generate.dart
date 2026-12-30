import '../generation.dart';
import 'erpv.dart' as erpv;
Future<void> main(List<String> args)async{
  if(args.isEmpty)throw ArgumentError('Usage: generate <generation> <shard> [smoke]');
  final config=GenerationConfig.load(args.first);
  switch(config.backend){
    case 'erpv': await erpv.main(args.sublist(1));
    default: throw StateError('Historical generation: use dataset/legacy and original workflow');
  }
}
