# MUZY

Pemutar musik Flutter dengan data dari YouTube Music (scraping InnerTube).

## Build APK di GitHub
1. Buat repository baru.
2. Unggah `muzy.zip` ke repository (Add file > Upload files).
3. Add file > Create new file, beri nama `.github/workflows/build.yml`,
   tempel isi file `build.yml`, lalu Commit.
4. Buka tab Actions dan tunggu sampai centang hijau.
5. Unduh `MUZY.apk` (universal) dari halaman Releases.

## Jika gagal
- Build merah: buka langkah yang merah dan salin pesan errornya.
- Lagu tidak mau diputar: YouTube mengubah sistemnya; perbaiki
  `lib/services/stream_source.dart`.

## Catatan
Memakai API tidak resmi, melanggar Ketentuan Layanan YouTube.
Untuk pemakaian pribadi; jangan diunggah ke Play Store.
