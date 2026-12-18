import 'package:firebase_core/firebase_core.dart';
import 'package:workmanager/workmanager.dart';

import 'firestore_sync_service.dart';

const String backgroundSyncTask = 'dailyReminderBackgroundSync';

@pragma('vm:entry-point')
void dailyReminderCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Firebase.initializeApp();
      if (task == backgroundSyncTask) {
        await FirestoreSyncService.syncCurrentUser();
      }
      return true;
    } catch (_) {
      // WorkManager dapat mencoba kembali pada kesempatan berikutnya.
      return false;
    }
  });
}

class BackgroundTaskService {
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    await Workmanager().initialize(dailyReminderCallbackDispatcher);
    _initialized = true;
  }

  /// Android mengatur waktu eksekusi aktual; interval periodik minimum sistem
  /// umumnya 15 menit. Jadwal enam jam dipakai untuk sinkronisasi hemat baterai.
  static Future<void> scheduleSync() async {
    await initialize();
    await Workmanager().registerPeriodicTask(
      'daily-reminder-cloud-sync',
      backgroundSyncTask,
      frequency: const Duration(hours: 6),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> cancelSync() async {
    await initialize();
    await Workmanager().cancelByUniqueName('daily-reminder-cloud-sync');
  }
}
