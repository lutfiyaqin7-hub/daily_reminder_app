# Daily Activity & Reminder — Petunjuk setelah perbaikan

## Fitur yang sudah disiapkan di kode
- Firebase Authentication: register, login, sesi otomatis, logout.
- SQLite: agenda dipisahkan menggunakan Firebase UID.
- Notifikasi lokal terjadwal dan izin Android.
- Preferensi notifikasi tersimpan dan dapat dinyalakan/dimatikan.
- Mode terang/gelap tersimpan menggunakan SharedPreferences.
- Firestore: pencadangan agenda lokal milik akun aktif.
- WorkManager: sinkronisasi berkala setiap 6 jam (waktu aktual ditentukan Android).

## Langkah wajib di Firebase Console
1. Buka Firebase Console dan pilih project yang sesuai dengan `google-services.json`.
2. Authentication > Sign-in method > aktifkan Email/Password.
3. Firestore Database > Create database.
4. Buka tab Rules dan publikasikan isi file `firestore.rules` dari project ini.
5. Pastikan Android app terdaftar dengan package `com.example.daily_reminder_app`.

## Jalankan di Windows PowerShell
Jalankan dari folder project:

```powershell
flutter pub get
flutter clean
flutter pub get
flutter analyze
flutter run
```

Jika analisis bersih dan aplikasi berhasil diuji di HP:

```powershell
flutter build apk --release
```

APK berada di `buildpp\outputslutter-apkpp-release.apk`.

## Pengujian manual wajib
1. Buat akun baru; pastikan diarahkan kembali ke Login.
2. Login; pastikan Dashboard muncul dan nama pengguna sesuai.
3. Tambah agenda dengan tanggal/jam di masa depan; pastikan muncul di daftar.
4. Coba akun kedua; agenda akun pertama tidak boleh terlihat.
5. Tandai selesai dan hapus agenda; pastikan perubahan tersimpan.
6. Aktifkan izin notifikasi; jadwalkan agenda uji beberapa menit ke depan.
7. Matikan notifikasi; pastikan pengingat dibatalkan. Aktifkan lagi untuk menjadwalkan agenda mendatang.
8. Aktifkan mode gelap, tutup aplikasi, buka lagi; tema harus tetap gelap.
9. Pastikan agenda muncul di Firestore pada `users/{UID}/activities`.

## Catatan batasan teknis
- WorkManager bukan alarm tepat waktu. Android menentukan kapan pekerjaan berkala dijalankan; alarm agenda tepat waktu ditangani `flutter_local_notifications`.
- Sinkronisasi Firestore pada versi ini mengunggah keadaan SQLite akun aktif ke cloud. SQLite tetap menjadi sumber utama data offline. Sinkronisasi multi-perangkat dua arah dan penanganan konflik belum diimplementasikan.
- Android dapat menunda pekerjaan latar belakang karena optimasi baterai. Pengguna mungkin perlu mengizinkan aktivitas latar belakang untuk aplikasi pada pengaturan perangkat.
- Exact alarm dan notifikasi memerlukan izin pengguna pada versi Android tertentu.
