import '../generation.dart';
import 'erpv.dart' as erpv;
import 'mlp.dart' as mlp;
Future<void> main(List<String> args)async{
  if(args.isEmpty)throw ArgumentError('Usage: generate <generation> <shard> [smoke]');
  final config=GenerationConfig.load(args.first);
  switch(config.backend){
    case 'erpv': await erpv.generate(args.sublist(1),config:config);
    case 'mlp': await mlp.generate(args.sublist(1),config:config);
    default: throw StateError('Historical generation: use dataset/legacy and original workflow');
  }
}
