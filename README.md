# MUZY

Pemutar musik Flutter dengan data dari YouTube Music (scraping InnerTube).

## Build APK di GitHub
1. Buat repository baru.
2. Unggah `muzy.zip` ke repository (Add file > Upload files).
3. Add file > Create new file, beri nama `.github/workflows/build.yml`,
   tempel isi file `build.yml`, lalu Commit.
4. Buka tab Actions dan tunggu sampai centang hijau.
5. Unduh `MUZY.apk` (universal) dari halaman Releases.

## Yang baru di v1.4
- Sumber lirik kini sama dengan BitChord: lrc.red, BiniLyrics, BetterLyrics
  (+ Portato), LyricsPlus, Unison, YouTube captions, YouTube Music (lirik
  berwaktu lewat klien Android Music), KuGou, LRCLIB, SimpMusic, Megalobiz,
  dan Genius. Ditambah NetEase, lyrics.ovh, dan Chordtela.
- Semua sumber ditanya bersamaan; hasil dipilih menurut urutan prioritas.
  ISRC dari BiniLyrics dibagikan ke lrc.red dan LyricsPlus.
- Hanya sorotan per baris (BitChord punya sorotan per kata).

## Yang baru di v1.3
- Font baru: Bricolage Grotesque (judul, lirik) + Plus Jakarta Sans (teks).
- Dock datar selebar layar: mini player bersampul persegi dengan garis
  progres di tepi atas, navbar teks dengan penanda aksen yang bergeser.
- Sumber lirik bertambah: Genius (teks lengkap) dan Chordtela (lagu
  Indonesia; chord dibuang, hanya lirik).

## Yang baru di v1.2
- Dock gabungan: mini player dan navigasi satu kapsul dengan lebar sama.
- Lirik dari LRCLIB, NetEase, YouTube Music, lyrics.ovh (pilih yang tersinkron),
  plus geser waktu lirik dan tombol cari ulang.
- Pencarian lengkap: Lagu + Video, gulir terus untuk memuat halaman berikutnya,
  riwayat pencarian.
- Render lebih halus: tanpa blur di dock, daftar dibangun malas (sliver),
  baris lagu hanya dibangun ulang saat perlu, gambar di-decode sesuai ukuran.

## Jika gagal
- Build merah: buka langkah yang merah dan salin pesan errornya.
- Lagu tidak mau diputar: YouTube mengubah sistemnya; perbaiki
  `lib/services/stream_source.dart`.

## Lisensi dan kredit
Daftar sumber lirik dan cara kerja penyedianya dialihkan dari BitChord
(https://github.com/kushagrasinghx/BitChord, GPLv3). Karena itu bagian
lirik aplikasi ini turunan BitChord: bila APK/kode dibagikan ke orang lain,
sumbernya harus ikut dibuka di bawah GPLv3. Kredit penyedia: lrc.red,
BiniLyrics, BetterLyrics, LyricsPlus, SimpMusic, Unison, Megalobiz, KuGou,
LRCLIB, Genius.

## Catatan
Memakai API tidak resmi, melanggar Ketentuan Layanan YouTube.
Untuk pemakaian pribadi; jangan diunggah ke Play Store.
