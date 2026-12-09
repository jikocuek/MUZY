import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _input = TextEditingController();
  Timer? _debounce;
  int _request = 0;
  bool _loading = false;
  String? _error;
  List<Song> _results = [];
  List<String> _suggestions = [];

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      _request++;
      setState(() {
        _results = [];
        _suggestions = [];
        _loading = false;
        _error = null;
      });
      return;
    }
    // Hasil langsung muncul saat mengetik.
    _debounce = Timer(
        const Duration(milliseconds: 450), () => _search(value.trim()));
    setState(() {});
  }

  Future<void> _search(String query) async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    unawaited(api.suggestions(query).then((s) {
      if (mounted && id == _request) setState(() => _suggestions = s);
    }).catchError((Object _) {}));
    try {
      final songs = await api.search(query);
      if (!mounted || id != _request) return;
      setState(() {
        _results = songs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || id != _request) return;
      setState(() {
        _error = 'Pencarian gagal. Cek koneksi internetmu.';
        _loading = false;
      });
    }
  }

  void _pick(String text) {
    _debounce?.cancel();
    _input.text = text;
    FocusScope.of(context).unfocus();
    _search(text);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Text('Cari', style: serif(40, weight: FontWeight.w800)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _input,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) _pick(v.trim());
              },
              style: sans(15),
              decoration: InputDecoration(
                hintText: 'Judul, artis, atau album',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _input.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _input.clear();
                          _onChanged('');
                        },
                      ),
                filled: true,
                fillColor: MuzyColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (_suggestions.isNotEmpty)
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                children: [
                  for (final s in _suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                          label: Text(s), onPressed: () => _pick(s)),
                    ),
                ],
              ),
            ),
          SizedBox(
            height: 2,
            child: _loading ? const LinearProgressIndicator() : null,
          ),
          Expanded(child: _body()),
        ],
      );

  Widget _body() {
    if (_error != null) {
      return Notice(_error!, onRetry: () => _search(_input.text.trim()));
    }
    if (_results.isEmpty) {
      if (_loading) {
        return const SingleChildScrollView(child: ListSkeleton());
      }
      return Notice(_input.text.isEmpty
          ? 'Ketik sesuatu, temukan lagumu.'
          : 'Belum ada hasil.');
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _results.length,
      itemBuilder: (_, i) => SongTile(
        song: _results[i],
        onTap: () {
          FocusScope.of(context).unfocus();
          player.playSong(_results[i]);
        },
      ),
    );
  }
}
