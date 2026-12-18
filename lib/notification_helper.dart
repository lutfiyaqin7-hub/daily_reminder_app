
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

class NotificationHelper {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  static const String _enabledKey = 'notifications_enabled';

  static Future<bool> get isEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledKey) ?? true;
  }

  static Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
    if (!enabled) await cancelAllNotifications();
  }

  // =====================================================
  // 1. INISIALISASI NOTIFIKASI
  // =====================================================

  static Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    // Pengguna aplikasi berada di Indonesia (WIB). Tetapkan zona waktu nyata
    // agar jadwal notifikasi tidak bergeser ke UTC pada perangkat Android.
    tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const settings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(settings);

    _initialized = true;
  }

  // =====================================================
  // 2. MEMINTA IZIN NOTIFIKASI
  // =====================================================

  static Future<bool> requestPermission() async {
    await init();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    if (android == null) return false;

    final notificationGranted =
        await android.requestNotificationsPermission();

    return notificationGranted ?? false;
  }

  // =====================================================
  // 3. MEMERIKSA IZIN ALARM TEPAT WAKTU
  // =====================================================

  static Future<bool> requestExactAlarmPermission() async {
    await init();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    if (android == null) return false;

    final granted = await android.canScheduleExactNotifications();

    if (granted == true) return true;

    return await android.requestExactAlarmsPermission() ?? false;
  }

  // =====================================================
  // 4. NOTIFIKASI LANGSUNG
  // =====================================================

  static Future<void> showNotification({
    int id = 0,
    String? title,
    String? body,
  }) async {
    await init();

    const androidDetails = AndroidNotificationDetails(
      'daily_reminder_channel',
      'Pengingat Harian',
      channelDescription: 'Notifikasi untuk tugas dan agenda harian',
      importance: Importance.max,
      priority: Priority.high,
    );

    const details = NotificationDetails(
      android: androidDetails,
    );

    await _plugin.show(
      id,
      title,
      body,
      details,
    );
  }

  // =====================================================
  // 5. MENJADWALKAN NOTIFIKASI
  // =====================================================

  static Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    await init();

    if (!await isEnabled) return;

    if (!scheduledDate.isAfter(DateTime.now())) {
      throw Exception('Waktu pengingat harus berada di masa depan.');
    }

    const androidDetails = AndroidNotificationDetails(
      'daily_reminder_scheduled_channel',
      'Alarm Pengingat Tugas',
      channelDescription: 'Alarm otomatis ketika waktu tugas tiba',
      importance: Importance.max,
      priority: Priority.high,
    );

    const details = NotificationDetails(
      android: androidDetails,
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final exactAllowed =
        await android?.canScheduleExactNotifications() ?? false;

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledDate, tz.local),
      details,
      androidScheduleMode: exactAllowed
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  // =====================================================
  // 6. MEMBATALKAN NOTIFIKASI
  // =====================================================

  static Future<void> cancelNotification(int id) async {
    await init();
    await _plugin.cancel(id);
  }

  // =====================================================
  // 7. MEMBATALKAN SEMUA NOTIFIKASI
  // =====================================================

  static Future<void> cancelAllNotifications() async {
    await init();
    await _plugin.cancelAll();
  }
}
