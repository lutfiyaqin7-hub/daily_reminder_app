# Daily Reminder App

Aplikasi Flutter untuk mengelola agenda dan pengingat harian.

## Fitur

- Firebase Authentication (email dan password).
- Penyimpanan agenda lokal menggunakan SQLite.
- Sinkronisasi agenda ke Cloud Firestore.
- Notifikasi lokal terjadwal dengan zona waktu WIB (Asia/Jakarta).
- Pengaturan notifikasi dan tema terang/gelap.
- Sinkronisasi berkala di latar belakang menggunakan Android WorkManager.

## Konfigurasi Firebase Android

Proyek ini menggunakan Firebase project `dailyreminderapp-ecca0`. File `android/app/google-services.json` harus berasal dari Firebase Android app dengan package name `com.example.daily_reminder_app`. Jangan mengganti package name tanpa mendaftarkan aplikasi Android baru di Firebase dan mengunduh ulang file konfigurasi.

Di Firebase Console:

1. Aktifkan **Authentication > Sign-in method > Email/Password**.
2. Buat/aktifkan **Cloud Firestore Database**.
3. Publikasikan aturan dari file `firestore.rules` (Firebase Console > Firestore Database > Rules), atau gunakan Firebase CLI dari root proyek dengan `firebase deploy --only firestore:rules`.

Aturan tersebut membatasi setiap akun agar hanya dapat mengakses `users/{uid}/activities` miliknya sendiri. Jangan menggunakan aturan publik `allow read, write: if true`.

## Menjalankan di Android

```bash
flutter clean
flutter pub get
flutter analyze
flutter run
```

Buat APK debug untuk pengujian:

```bash
flutter build apk --debug
```

APK berada di `build/app/outputs/flutter-apk/app-debug.apk`.

## Catatan pengujian

- Berikan izin notifikasi saat diminta Android.
- Pengingat dijadwalkan menggunakan zona waktu Asia/Jakarta. Ketepatan alarm tetap mengikuti kebijakan Android dan izin exact alarm pada perangkat.
- WorkManager adalah pekerjaan periodik; Android menentukan waktu eksekusi aktual dan dapat menundanya untuk optimasi baterai.
- Uji registrasi/login dengan akun uji, tambah/hapus agenda, notifikasi saat aplikasi ditutup, mode gelap, sinkronisasi online, dan pemulihan data setelah instalasi pada perangkat lain.
