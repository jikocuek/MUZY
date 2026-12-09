import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../models/song.dart';
import '../services/ytmusic.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';

enum _Filter { all, songs, videos }

const _tryList = [
  'lagu indonesia terbaru',
  'dangdut koplo',
  'lofi chill',
  'kpop hits',
  'akustik santai',
  'top global hits',
  'lagu galau',
  'tiktok viral',
];

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _debounce;
  int _request = 0;

  _Filter _filter = _Filter.all;
  String _query = '';
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  List<Song> _results = [];
  List<String> _suggestions = [];
  String? _songsNext;
  String? _videosNext;

  bool get _hasMore => _songsNext != null || _videosNext != null;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels > p.maxScrollExtent - 800) _loadMore();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      _request++;
      setState(() {
        _query = '';
        _results = [];
        _suggestions = [];
        _loading = false;
        _loadingMore = false;
        _error = null;
        _songsNext = _videosNext = null;
      });
      return;
    }
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<SearchPage?> _safe(Future<SearchPage> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  static List<Song> _dedupe(Iterable<Song> songs) {
    final seen = <String>{};
    return songs.where((s) => seen.add(s.id)).toList();
  }

  Future<void> _search(String q) async {
    final id = ++_request;
    setState(() {
      _query = q;
      _loading = true;
      _loadingMore = false;
      _error = null;
      _songsNext = _videosNext = null;
    });
    unawaited(api.suggestions(q).then((s) {
      if (mounted && id == _request) setState(() => _suggestions = s);
    }).catchError((Object _) {}));

    final wantSongs = _filter != _Filter.videos;
    final wantVideos = _filter != _Filter.songs;
    final pages = await Future.wait<SearchPage?>([
      wantSongs
          ? _safe(api.searchPage(q))
          : Future<SearchPage?>.value(null),
      wantVideos
          ? _safe(api.searchPage(q, videos: true))
          : Future<SearchPage?>.value(null),
    ]);
    if (!mounted || id != _request) return;

    final s = pages[0];
    final v = pages[1];
    if (s == null && v == null) {
      setState(() {
        _error = 'Pencarian gagal. Cek koneksi internetmu.';
        _loading = false;
      });
      return;
    }
    setState(() {
      _results = _dedupe([...?s?.songs, ...?v?.songs]);
      _songsNext = s?.next;
      _videosNext = v?.next;
      _loading = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final songsToken = _songsNext;
    final videosToken = _videosNext;
    final id = _request;
    setState(() => _loadingMore = true);
    final pages = await Future.wait<SearchPage?>([
      songsToken == null
          ? Future<SearchPage?>.value(null)
          : _safe(api.searchMore(songsToken)),
      videosToken == null
          ? Future<SearchPage?>.value(null)
          : _safe(api.searchMore(videosToken)),
    ]);
    if (!mounted || id != _request) return;

    final s = pages[0];
    final v = pages[1];
    final seen = _results.map((e) => e.id).toSet();
    final fresh = _dedupe([...?s?.songs, ...?v?.songs])
        .where((e) => !seen.contains(e.id))
        .toList();
    setState(() {
      _results = [..._results, ...fresh];
      // Gagal sementara: token dipertahankan agar bisa dicoba lagi.
      _songsNext = songsToken == null
          ? null
          : (s == null ? songsToken : (s.songs.isEmpty ? null : s.next));
      _videosNext = videosToken == null
          ? null
          : (v == null ? videosToken : (v.songs.isEmpty ? null : v.next));
      _loadingMore = false;
    });
  }

  void _setFilter(_Filter f) {
    if (f == _filter) return;
    setState(() => _filter = f);
    if (_query.isNotEmpty) _search(_query);
  }

  void _pick(String text) {
    _debounce?.cancel();
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.unfocus();
    library.addSearch(text);
    _search(text);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final dock = MediaQuery.paddingOf(context).bottom;
    final bottom = keyboard > 0 ? keyboard + 16 : dock;
    final typing = _input.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader('Cari'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _input,
            focusNode: _focus,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) {
              if (v.trim().isNotEmpty) _pick(v.trim());
            },
            style: sans(15),
            cursorColor: MuzyColors.accent,
            decoration: InputDecoration(
              hintText: 'Judul, artis, atau album',
              hintStyle: sans(15, color: MuzyColors.muted),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: !typing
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
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide(
                    color: MuzyColors.accent.withValues(alpha: .6)),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: typing
              ? Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Segmented(
                    labels: const ['Semua', 'Lagu', 'Video'],
                    index: _filter.index,
                    onChanged: (i) => _setFilter(_Filter.values[i]),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        if (_suggestions.isNotEmpty && typing)
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              children: [
                for (final s in _suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child:
                        ActionChip(label: Text(s), onPressed: () => _pick(s)),
                  ),
              ],
            ),
          ),
        SizedBox(
          height: 2,
          child: _loading
              ? const LinearProgressIndicator(
                  color: MuzyColors.accent, backgroundColor: Colors.transparent)
              : null,
        ),
        Expanded(child: _body(bottom, typing)),
      ],
    );
  }

  Widget _body(double bottom, bool typing) {
    if (!typing && _query.isEmpty) return _idle(bottom);
    if (_error != null && _results.isEmpty) {
      return Notice(_error!, onRetry: () => _search(_query));
    }
    if (_results.isEmpty) {
      if (_loading) {
        return const SingleChildScrollView(
            physics: NeverScrollableScrollPhysics(), child: ListSkeleton());
      }
      return Notice(_query.isEmpty
          ? 'Ketik sesuatu, temukan lagumu.'
          : 'Belum ada hasil untuk "$_query".');
    }
    return ListView.builder(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: bottom),
      itemCount: _results.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 6),
            child: Text(
              '${_results.length}${_hasMore ? '+' : ''} hasil',
              style: sans(12,
                  weight: FontWeight.w600,
                  color: MuzyColors.muted,
                  spacing: .6),
            ),
          );
        }
        if (i == _results.length + 1) return _footer();
        final song = _results[i - 1];
        return SongTile(
          key: ValueKey(song.id),
          song: song,
          onTap: () {
            _focus.unfocus();
            if (_query.isNotEmpty) library.addSearch(_query);
            player.playSong(song);
          },
        );
      },
    );
  }

  Widget _footer() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
                strokeWidth: 2.4, color: MuzyColors.accent),
          ),
        ),
      );
    }
    if (_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: TextButton(
              onPressed: _loadMore, child: const Text('Muat lebih banyak')),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Center(
        child: Text('Itu semua hasilnya',
            style: serif(14, color: MuzyColors.muted, italic: true)),
      ),
    );
  }

  Widget _idle(double bottom) => ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final history = library.searches;
          return ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.only(bottom: bottom),
            children: [
              if (history.isNotEmpty) ...[
                SectionTitle(
                  'Terakhir dicari',
                  action: TextButton(
                      onPressed: library.clearSearches,
                      child: const Text('Hapus')),
                ),
                for (final h in history.take(6))
                  Pressable(
                    onTap: () => _pick(h),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 4, 8, 4),
                      child: Row(children: [
                        const Icon(Icons.history_rounded,
                            size: 20, color: MuzyColors.muted),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(h,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: sans(15)),
                        ),
                        IconButton(
                          tooltip: 'Hapus',
                          onPressed: () => library.removeSearch(h),
                          icon: const Icon(Icons.close_rounded,
                              size: 18, color: MuzyColors.muted),
                        ),
                      ]),
                    ),
                  ),
              ],
              const SectionTitle('Coba cari', kicker: 'Ide'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in _tryList)
                    ActionChip(label: Text(t), onPressed: () => _pick(t)),
                ]),
              ),
            ],
          );
        },
      );
}
