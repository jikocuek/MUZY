import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';

class Library extends ChangeNotifier {
  List<Song> favorites = [];
  List<Song> recent = [];
  SharedPreferences? _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    favorites = _read('favorites');
    recent = _read('recent');
    notifyListeners();
  }

  List<Song> _read(String key) {
    final out = <Song>[];
    for (final s in _prefs?.getStringList(key) ?? const <String>[]) {
      try {
        out.add(Song.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    return out;
  }

  void _write(String key, List<Song> songs) {
    _prefs?.setStringList(
        key, songs.map((s) => jsonEncode(s.toJson())).toList());
  }

  bool isFavorite(String id) => favorites.any((s) => s.id == id);

  void toggleFavorite(Song song) {
    if (isFavorite(song.id)) {
      favorites = favorites.where((s) => s.id != song.id).toList();
    } else {
      favorites = [song, ...favorites];
    }
    _write('favorites', favorites);
    notifyListeners();
  }

  void addRecent(Song song) {
    recent = [song, ...recent.where((s) => s.id != song.id)].take(30).toList();
    _write('recent', recent);
    notifyListeners();
  }
}
