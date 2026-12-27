part of '../search.dart';

SearchResult search(SearchRequest request){
  final model=request.model;
  if(model!=null){
    final g=request.full??request.observation!.sample(Random(request.seed));
    if(!model.compatibleGame(g))throw StateError('Neural model incompatible with rotation');
  }
  if(request.full!=null){
    return _Minimax(request.player,request.millis,model,request.quiescence).run(request.full!,request.depth);
  }
  if(request.sampled||request.depth==1){
    return sampledDecision(request.observation!,request.player,request.depth,Random(request.seed),
      model?.score??heuristicScore,millis:request.millis,iterative:true,quiescence:request.quiescence);
  }
  return hiddenSearch(request);
}

void _worker((SendPort,SearchRequest) input){
  try{input.$1.send(search(input.$2));}
  catch(e){input.$1.send('Erreur moteur : $e');}
}
/// Kill the worker on cancellation, not just its UI callback.
class SearchJob{
  final ReceivePort _port=ReceivePort();
  final Completer<SearchResult?> _result=Completer<SearchResult?>();
  Isolate? _isolate;
  bool _cancelled=false;
  Future<SearchResult?> run(SearchRequest request) async{
    if(_cancelled)return null;
    final subscription=_port.listen((value){
      if(_result.isCompleted)return;
      if(value is SearchResult){_result.complete(value);}
      else{_result.completeError(StateError(value.toString()));}
    });
    try{
      _isolate=await Isolate.spawn(_worker,(_port.sendPort,request));
      if(_cancelled){_isolate?.kill(priority:Isolate.immediate);return null;}
      return await _result.future;
    }finally{_isolate?.kill();_port.close();await subscription.cancel();}
  }
  void cancel(){
    _cancelled=true;_isolate?.kill(priority:Isolate.immediate);_port.close();
    if(!_result.isCompleted)_result.complete(null);
  }
}
