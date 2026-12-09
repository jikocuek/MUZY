import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';

class Library extends ChangeNotifier {
  List<Song> favorites = [];
  List<Song> recent = [];
  List<String> searches = [];

  /// Dipantau per-lagu agar baris daftar tidak dibangun ulang tanpa perlu.
  final favIds = ValueNotifier<Set<String>>(<String>{});

  SharedPreferences? _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    favorites = _read('favorites');
    recent = _read('recent');
    searches = _prefs?.getStringList('searches') ?? [];
    favIds.value = favorites.map((s) => s.id).toSet();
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

  bool isFavorite(String id) => favIds.value.contains(id);

  void toggleFavorite(Song song) {
    if (isFavorite(song.id)) {
      favorites = favorites.where((s) => s.id != song.id).toList();
    } else {
      favorites = [song, ...favorites];
    }
    favIds.value = favorites.map((s) => s.id).toSet();
    _write('favorites', favorites);
    notifyListeners();
  }

  void addRecent(Song song) {
    recent = [song, ...recent.where((s) => s.id != song.id)].take(50).toList();
    _write('recent', recent);
    notifyListeners();
  }

  void clearRecent() {
    recent = [];
    _write('recent', recent);
    notifyListeners();
  }

  void addSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    searches = [
      q,
      ...searches.where((s) => s.toLowerCase() != q.toLowerCase()),
    ].take(12).toList();
    _prefs?.setStringList('searches', searches);
    notifyListeners();
  }

  void removeSearch(String query) {
    searches = searches.where((s) => s != query).toList();
    _prefs?.setStringList('searches', searches);
    notifyListeners();
  }

  void clearSearches() {
    searches = [];
    _prefs?.setStringList('searches', searches);
    notifyListeners();
  }
}
