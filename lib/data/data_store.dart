import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'game_data.dart';

class DataStore extends ChangeNotifier {
  DataStore._();
  static final instance=DataStore._();
  GameData? data;
  String? selectedId, error;
  bool busy=false;
  static const base='https://raw.githubusercontent.com/Alewep/mindbug-training/main/';
  static const cacheKey='data_snapshot_v1', selectionKey='rotation_selection_v1';
  RotationDefinition? get selected => data?.rotations[selectedId];
  Future<void> initialize() async {
    busy=true; notifyListeners();
    try {
      final bundled=GameData.parse(await rootBundle.loadString('data/snapshots/v3.json'));
      data=bundled;
      try {
        final prefs=await SharedPreferences.getInstance();
        final raw=prefs.getString(cacheKey);
        if(raw!=null) {
          final cached=GameData.parse(raw);
          if(cached.revision>=bundled.revision) data=cached;
        }
        selectedId=prefs.getString(selectionKey);
      } catch(_) { error='Cache invalide ; données embarquées utilisées.'; }
      _chooseDefault();
    } catch(e) { error='Chargement impossible : $e'; }
    finally {busy=false;notifyListeners();}
  }
  void _chooseDefault() {
    if(data!=null&&!data!.rotations.containsKey(selectedId)) selectedId=data!.rotations.keys.first;
  }
  Future<void> select(String id) async {
    if(data?.rotations.containsKey(id)!=true) return;
    selectedId=id;notifyListeners();
    try {await (await SharedPreferences.getInstance()).setString(selectionKey,id);}
    catch(_) {error='Sélection non sauvegardée.';notifyListeners();}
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
      final revision=m['revision'] as int, path=m['snapshot'] as String;
      if(m['schema']!=1||!RegExp(r'^data/snapshots/v[0-9]+\.json$').hasMatch(path)) {
        throw const FormatException('Manifest incompatible');
      }
      if(revision<=(data?.revision??0)) {error='Données déjà à jour.';return;}
      final next=GameData.parse(await _get(path));
      if(next.revision!=revision) throw const FormatException('Révision incohérente');
      await _save(next);
      error='Données mises à jour.';
    } catch(e) {error='Mise à jour refusée : $e';}
    finally {busy=false;notifyListeners();}
  }
  Future<void> importSnapshot(String raw) async {
    if(busy)return;
    busy=true;error=null;notifyListeners();
    try {final next=GameData.parse(raw);
      if(next.revision<(data?.revision??0)) throw const FormatException('Révision plus ancienne');
      await _save(next);error='Import effectué.';
    } catch(e) {error='Import refusé : $e';}
    finally {busy=false;notifyListeners();}
  }
  Future<void> _save(GameData next) async {
    final prefs=await SharedPreferences.getInstance();
    if(!await prefs.setString(cacheKey,next.raw)) throw const FileSystemException('Cache non enregistré');
    data=next;_chooseDefault();
  }
}
