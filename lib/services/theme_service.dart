import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Pengaturan tema global aplikasi
final ValueNotifier<ThemeMode> themeModeNotifier =
    ValueNotifier(ThemeMode.light);

// Mengambil pengaturan tema yang tersimpan
Future<void> initializeTheme() async {
  final prefs = await SharedPreferences.getInstance();

  final isDarkMode = prefs.getBool('dark_mode') ?? false;

  themeModeNotifier.value =
      isDarkMode ? ThemeMode.dark : ThemeMode.light;
}

// Mengubah dan menyimpan tema
Future<void> changeTheme(bool isDarkMode) async {
  final prefs = await SharedPreferences.getInstance();

  await prefs.setBool('dark_mode', isDarkMode);

  themeModeNotifier.value =
      isDarkMode ? ThemeMode.dark : ThemeMode.light;
}