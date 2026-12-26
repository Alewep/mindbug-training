import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'game_data.dart';
import 'app_language.dart';

class DataStore extends ChangeNotifier {
  DataStore._();
  static final instance=DataStore._();
  GameData? data;
  String? selectedId, error;
  bool busy=false;
  String get language=>AppLanguage.current;
  Future<void> setLanguage(String value) async {
    if(value!='fr'&&value!='en')return;
    AppLanguage.current=value;notifyListeners();
    try{await (await SharedPreferences.getInstance()).setString('app_language',value);}catch(_){error=tr('Langue non sauvegardée.','Language not saved.');notifyListeners();}
  }
  static const base='https://raw.githubusercontent.com/Alewep/mindbug-training/main/';
  static const cacheKey='data_snapshot_v1', selectionKey='rotation_selection_v1';
  RotationDefinition? get selected => data?.rotations[selectedId];
  Future<void> initialize() async {
    busy=true; notifyListeners();
    try {
      final bundled=GameData.fromParts(await rootBundle.loadString('data/cards/catalog.json'),[await rootBundle.loadString('data/rotations/online_capture.json')],revision:4);
      data=bundled;
      try {
        final prefs=await SharedPreferences.getInstance();
        AppLanguage.current=prefs.getString('app_language')=='en'?'en':'fr';
        final raw=prefs.getString(cacheKey);
        if(raw!=null) {
          final cached=GameData.parse(raw);
          if(cached.revision>=bundled.revision) data=cached;
        }
        selectedId=prefs.getString(selectionKey);
      } catch(_) { error=tr('Cache invalide ; données embarquées utilisées.','Invalid cache; using bundled data.'); }
      _chooseDefault();
    } catch(e) { error=tr('Chargement impossible : $e','Could not load: $e'); }
    finally {busy=false;notifyListeners();}
  }
  void _chooseDefault() {
    if(data!=null&&!data!.rotations.containsKey(selectedId)) selectedId=data!.rotations.keys.first;
  }
  Future<void> select(String id) async {
    if(data?.rotations.containsKey(id)!=true) return;
    selectedId=id;notifyListeners();
    try {await (await SharedPreferences.getInstance()).setString(selectionKey,id);}
    catch(_) {error=tr('Sélection non sauvegardée.','Selection not saved.');notifyListeners();}
  }
  Future<String> _get(String path) async {
    final client=HttpClient()..connectionTimeout=const Duration(seconds:8);
    try {
      final req=await client.getUrl(Uri.parse('$base$path'));
      req.followRedirects=false;
      final res=await req.close().timeout(const Duration(seconds:12));
      if(res.statusCode!=200) throw HttpException('HTTP ${res.statusCode}');
      final bytes=<int>[];
      await for(final chunk in res.timeout(const Duration(seconds:12))) {
        bytes.addAll(chunk);
        if(bytes.length>2000000) throw const FormatException('Fichier trop volumineux');
      }
      return utf8.decode(bytes);
    } finally {client.close(force:true);}
  }
  Future<void> update() async {
    if(busy)return;
    busy=true;error=null;notifyListeners();
    try {
      final m=jsonDecode(await _get('data/manifest.json')) as Map<String,dynamic>;
      final revision=m['revision'] as int;
      if(revision<=(data?.revision??0)){error=tr('Données déjà à jour.','Data is up to date.');return;}
      if(m['schema']!=2)throw const FormatException('Unsupported manifest');
      final catalog=m['catalog'] as String;
      final paths=List<String>.from(m['rotations'] as List);
      if(!RegExp(r'^data/cards/[a-z0-9_]+\.json$').hasMatch(catalog)||
        paths.isEmpty||paths.any((p)=>!RegExp(r'^data/rotations/[a-z0-9_]+\.json$').hasMatch(p)))throw const FormatException('Invalid data path');
      final next=GameData.fromParts(await _get(catalog),await Future.wait(paths.map(_get)),revision:revision);
      await _save(next);
      error=tr('Données mises à jour.','Data updated.');
    } catch(e) {error=tr('Mise à jour refusée : $e','Update rejected: $e');}
    finally {busy=false;notifyListeners();}
  }
  Future<void> importSnapshot(String raw) async {
    if(busy)return;
    busy=true;error=null;notifyListeners();
    try {final next=GameData.parse(raw);
      if(next.revision<(data?.revision??0)) throw const FormatException('Révision plus ancienne');
      await _save(next);error=tr('Import effectué.','Import complete.');
    } catch(e) {error=tr('Import refusé : $e','Import rejected: $e');}
    finally {busy=false;notifyListeners();}
  }
  Future<void> _save(GameData next) async {
    final prefs=await SharedPreferences.getInstance();
    if(!await prefs.setString(cacheKey,next.raw)) throw const FileSystemException('Cache non enregistré');
    data=next;_chooseDefault();
  }
}
