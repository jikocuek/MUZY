// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../models/song.dart';
import 'library.dart';
import 'stream_source.dart';
import 'ytmusic.dart';

class PlayerController extends ChangeNotifier {
  PlayerController(this.api, this.library) {
    _subs.add(audio.currentIndexStream.listen((i) {
      if (_loading || i == null || i >= queue.length) return;
      index = i;
      error = null;
      _syncSong();
      library.addRecent(queue[i]);
      notifyListeners();
      _extendIfNeeded();
    }));
    _subs.add(audio.errorStream.listen((_) => _fail()));
    _initSession();
  }

  final YtMusic api;
  final Library library;
  final AudioPlayer audio = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];

  List<Song> queue = [];
  int index = 0;
  String? error;
  ConcatenatingAudioSource? _playlist;
  int _generation = 0;
  bool _extending = false;
  bool _loading = false;

  /// Berubah hanya saat lagu berganti, supaya UI tidak dibangun ulang
  /// setiap kali status pemutar lain berubah.
  final songNotifier = ValueNotifier<Song?>(null);

  Song? get current => queue.isEmpty ? null : queue[index];

  void _syncSong() {
    final s = current;
    if (songNotifier.value?.id != s?.id) songNotifier.value = s;
  }

  Future<void> _initSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  AudioSource _source(Song s) => YtAudioSource(
        s.id,
        tag: MediaItem(
          id: s.id,
          title: s.title,
          artist: s.artist,
          album: s.album.isEmpty ? null : s.album,
          duration: s.duration,
          artUri: Uri.parse(s.artwork),
        ),
      );

  Future<void> playList(List<Song> songs, int start) async {
    if (songs.isEmpty) return;
    final gen = ++_generation;
    error = null;
    queue = List.of(songs);
    index = start.clamp(0, songs.length - 1);
    _loading = true;
    _syncSong();
    notifyListeners();
    try {
      final playlist = ConcatenatingAudioSource(
        useLazyPreparation: true,
        children: queue.map(_source).toList(),
      );
      _playlist = playlist;
      await audio.setAudioSource(playlist, initialIndex: index);
      if (gen != _generation) return;
      _loading = false;
      unawaited(audio.play());
      library.addRecent(queue[index]);
      unawaited(_extendIfNeeded());
    } on PlayerInterruptedException {
      // Pengguna sudah memilih lagu lain.
    } catch (_) {
      if (gen == _generation) _fail();
    } finally {
      if (gen == _generation) _loading = false;
    }
  }

  /// Putar satu lagu lalu isi antrean dengan radio.
  Future<void> playSong(Song song) => playList([song], 0);

  Future<void> _extendIfNeeded() async {
    final playlist = _playlist;
    if (_extending || playlist == null || index < queue.length - 2) return;
    _extending = true;
    final gen = _generation;
    try {
      final more = await api.radio(queue.last.id);
      if (gen != _generation) return;
      final ids = queue.map((s) => s.id).toSet();
      final fresh = more.where((s) => !ids.contains(s.id)).take(20).toList();
      if (fresh.isNotEmpty) {
        queue = [...queue, ...fresh];
        await playlist.addAll(fresh.map(_source).toList());
        notifyListeners();
      }
    } catch (_) {
      // Radio hanya tambahan; antrean yang ada tetap jalan.
    } finally {
      _extending = false;
    }
  }

  void _fail() {
    error = 'Lagu ini gagal diputar. Cek internet lalu coba lagi.';
    final s = current;
    if (s != null) StreamResolver.instance.forget(s.id);
    notifyListeners();
  }

  Future<void> retry() => playList(queue, index);

  void toggle() {
    if (error != null) {
      retry();
    } else if (audio.processingState == ProcessingState.completed) {
      audio.seek(Duration.zero, index: 0);
      audio.play();
    } else if (audio.playing) {
      audio.pause();
    } else {
      audio.play();
    }
  }

  Future<void> next() async {
    if (audio.hasNext) await audio.seekToNext();
  }

  Future<void> previous() async {
    if (audio.position > const Duration(seconds: 4) || !audio.hasPrevious) {
      await audio.seek(Duration.zero);
    } else {
      await audio.seekToPrevious();
    }
  }

  Future<void> jumpTo(int i) async {
    await audio.seek(Duration.zero, index: i);
    unawaited(audio.play());
  }

  Future<void> toggleShuffle() async {
    final on = !audio.shuffleModeEnabled;
    if (on) await audio.shuffle();
    await audio.setShuffleModeEnabled(on);
    notifyListeners();
  }

  Future<void> cycleRepeat() async {
    const order = [LoopMode.off, LoopMode.all, LoopMode.one];
    await audio.setLoopMode(order[(order.indexOf(audio.loopMode) + 1) % 3]);
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    songNotifier.dispose();
    audio.dispose();
    super.dispose();
  }
}
