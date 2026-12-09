import '../app.dart';
import '../models/song.dart';

/// Isi beranda per suasana; semuanya diambil langsung dari YouTube Music.
const moods = <String, Map<String, String>>{
  'Untukmu': {
    'Sedang Hangat': 'lagu hits indonesia terbaru',
    'Dunia Mendengar': 'top global hits',
    'Santai Sore': 'lagu indie indonesia santai',
    'K-Wave': 'kpop hits terbaru',
  },
  'Santai': {
    'Pelan-Pelan': 'lagu santai indonesia',
    'Akustik': 'akustik santai',
    'Lo-Fi': 'lofi chill',
  },
  'Galau': {
    'Teman Galau': 'lagu galau indonesia terbaru',
    'Sad Songs': 'sad songs hits',
    'Lawas Menyayat': 'lagu galau 2000an indonesia',
  },
  'Semangat': {
    'Penuh Tenaga': 'lagu semangat',
    'Olahraga': 'workout hits',
    'Pesta': 'party hits',
  },
  'Dangdut': {
    'Goyang': 'dangdut koplo terbaru',
    'Klasik': 'dangdut lawas terbaik',
  },
  'K-Pop': {
    'Baru Rilis': 'kpop hits terbaru',
    'Grup Perempuan': 'kpop girl group',
    'Grup Laki-Laki': 'kpop boy group',
  },
};

final _cache = <String, Future<List<Shelf>>>{};

Future<List<Shelf>> loadFeed(String mood, {bool refresh = false}) {
  if (refresh) _cache.remove(mood);
  return _cache.putIfAbsent(mood, () {
    final future = _fetch(mood);
    // Hasil gagal dibuang agar bisa dicoba lagi.
    future.then<void>((_) {}, onError: (Object _) {
      _cache.remove(mood);
    });
    return future;
  });
}

Future<List<Shelf>> _fetch(String mood) async {
  Object? error;
  final shelves = await Future.wait(moods[mood]!.entries.map((e) async {
    try {
      return Shelf(e.key, await api.search(e.value));
    } catch (x) {
      error = x;
      return Shelf(e.key, const []);
    }
  }));
  final filled = shelves.where((s) => s.songs.isNotEmpty).toList();
  if (filled.isEmpty) throw error ?? Exception('Kosong');
  return filled;
}
