
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../database_helper.dart';
import '../notification_helper.dart';
import '../services/firestore_sync_service.dart';
import '../services/background_task_service.dart';
import 'login_page.dart';
import 'settings_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final AuthService _authService = AuthService();

  List<Map<String, dynamic>> _activities = [];

  String _userId = '';
  String _userName = 'Pengguna';

  bool _loading = true;

  static const Color primary = Color(0xFF4F46E5);
  static const Color secondary = Color(0xFF818CF8);

  static const Map<String, int> _monthNumbers = {
    'Januari': 1,
    'Februari': 2,
    'Maret': 3,
    'April': 4,
    'Mei': 5,
    'Juni': 6,
    'Juli': 7,
    'Agustus': 8,
    'September': 9,
    'Oktober': 10,
    'November': 11,
    'Desember': 12,
  };

  @override
  void initState() {
    super.initState();
    _initializeDashboard();
  }

  // =====================================================
  // 1. INISIALISASI DASHBOARD
  // =====================================================

  Future<void> _initializeDashboard() async {
    final user = _authService.currentUser;

    if (user == null) {
      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }

    _userId = user.uid;

    _userName = user.displayName?.isNotEmpty == true
        ? user.displayName!
        : user.email?.split('@').first ?? 'Pengguna';

    await _refreshActivities();
    // Jadwalkan sinkronisasi berkala; agenda tetap tersimpan lokal saat offline.
    try {
      await BackgroundTaskService.scheduleSync();
      await FirestoreSyncService.syncCurrentUser();
    } catch (e) {
      debugPrint("Sinkronisasi online belum tersedia: $e");
    }
  }

  // =====================================================
  // 2. MEMUAT AGENDA
  // =====================================================

  Future<void> _refreshActivities() async {
    try {
      if (_userId.isEmpty) return;

      final data = await DatabaseHelper.instance.getActivities(_userId);

      if (!mounted) return;

      setState(() {
        _activities = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);
      _showMessage('Gagal memuat agenda: $e');
    }
  }

  // =====================================================
  // 3. MENGUBAH FORMAT TANGGAL DAN JAM MENJADI DATETIME
  // Format tanggal: Senin, 18 Desember 2026
  // Format jam: 20:00 WIB
  // =====================================================

  DateTime? _parseActivityDateTime(String date, String time) {
    try {
      final dateParts = date.split(',');

      if (dateParts.length < 2) return null;

      final dateValues = dateParts[1].trim().split(
        RegExp(r'\s+'),
      );

      if (dateValues.length != 3) return null;

      final day = int.parse(dateValues[0]);
      final month = _monthNumbers[dateValues[1]];
      final year = int.parse(dateValues[2]);

      if (month == null) return null;

      final timeValue = time.trim().split(' ').first;
      final timeParts = timeValue.split(':');

      if (timeParts.length != 2) return null;

      final hour = int.parse(timeParts[0]);
      final minute = int.parse(timeParts[1]);

      final result = DateTime(year, month, day, hour, minute);

      // Memastikan tanggal tidak berubah karena input yang tidak valid.
      if (result.year != year ||
          result.month != month ||
          result.day != day ||
          result.hour != hour ||
          result.minute != minute) {
        return null;
      }

      return result;
    } catch (_) {
      return null;
    }
  }

  // =====================================================
  // 4. MENJADWALKAN NOTIFIKASI AGENDA
  // =====================================================

  Future<bool> _scheduleActivityNotification(
    Map<String, dynamic> activity,
  ) async {
    try {
      if (!await NotificationHelper.isEnabled) return false;

      final id = activity['id'] as int;

      final title = activity['title']?.toString() ?? 'Agenda';

      final date = activity['date']?.toString() ?? '';
      final time = activity['time']?.toString() ?? '';

      final scheduledDate = _parseActivityDateTime(date, time);

      if (scheduledDate == null) {
        return false;
      }

      if (!scheduledDate.isAfter(DateTime.now())) {
        return false;
      }

      final notificationPermission =
          await NotificationHelper.requestPermission();

      if (!notificationPermission) {
        return false;
      }

      // Jika izin exact alarm tidak diberikan, helper akan memakai alarm
      // inexact agar pengingat tetap dapat dijadwalkan oleh Android.
      await NotificationHelper.requestExactAlarmPermission();

      await NotificationHelper.scheduleNotification(
        id: id,
        title: 'Pengingat Agenda',
        body: '$title akan dimulai sekarang.',
        scheduledDate: scheduledDate,
      );

      return true;
    } catch (e) {
      debugPrint('Gagal menjadwalkan notifikasi: $e');
      return false;
    }
  }

  // =====================================================
  // 5. MENAMBAHKAN AGENDA
  // =====================================================

  Future<void> _addNewActivity(
    String title,
    String date,
    String time,
    String category,
  ) async {
    if (_userId.isEmpty) {
      throw Exception('Akun pengguna tidak ditemukan.');
    }

    final scheduledDate = _parseActivityDateTime(date, time);

    if (scheduledDate == null) {
      throw Exception('Format tanggal atau jam tidak valid.');
    }

    if (!scheduledDate.isAfter(DateTime.now())) {
      throw Exception('Tanggal dan jam agenda harus di masa depan.');
    }

    // Simpan agenda terlebih dahulu ke SQLite.
    final id = await DatabaseHelper.instance.insertActivity(_userId, {
      'title': title,
      'date': date,
      'time': time,
      'category': category,
      'is_active': 0,
      'user_id': _userId,
    });

    await _refreshActivities();
    try { await FirestoreSyncService.syncCurrentUser(); } catch (e) { debugPrint("Sinkronisasi agenda gagal: $e"); }

    // ID SQLite digunakan sebagai ID notifikasi.
    final notificationCreated = await _scheduleActivityNotification({
      'id': id,
      'title': title,
      'date': date,
      'time': time,
    });

    if (!mounted) return;

    if (notificationCreated) {
      _showMessage('Agenda berhasil disimpan dan pengingat dijadwalkan.');
    } else {
      _showMessage(
        'Agenda tersimpan, tetapi notifikasi belum berhasil dijadwalkan. '
        'Periksa izin notifikasi dan alarm perangkat.',
      );
    }
  }

  // =====================================================
  // 6. MENGHAPUS AGENDA
  // =====================================================

  Future<void> _deleteActivity(int id) async {
    try {
      await DatabaseHelper.instance.deleteActivity(id, _userId);

      // Batalkan notifikasi dengan ID agenda yang sama.
      await NotificationHelper.cancelNotification(id);

      await _refreshActivities();
      try { await FirestoreSyncService.syncCurrentUser(); } catch (e) { debugPrint("Sinkronisasi hapus gagal: $e"); }

      if (!mounted) return;

      _showMessage('Agenda berhasil dihapus.');
    } catch (e) {
      if (!mounted) return;
      _showMessage('Gagal menghapus agenda: $e');
    }
  }

  // =====================================================
  // 7. MENGUBAH STATUS AGENDA
  // =====================================================

  Future<void> _toggleActivity(int id, bool isDone) async {
    try {
      await DatabaseHelper.instance.updateActivity(
        id,
        isDone ? 1 : 0,
        _userId,
      );

      if (isDone) {
        // Agenda selesai: batalkan pengingat.
        await NotificationHelper.cancelNotification(id);
      } else {
        // Agenda diaktifkan kembali: jadwalkan ulang.
        final activity = _activities.firstWhere(
          (item) => item['id'] == id,
        );

        await _scheduleActivityNotification(activity);
      }

      await _refreshActivities();
      try { await FirestoreSyncService.syncCurrentUser(); } catch (e) { debugPrint("Sinkronisasi status gagal: $e"); }

      if (!mounted) return;

      _showMessage(
        isDone
            ? 'Agenda ditandai selesai.'
            : 'Agenda diaktifkan kembali.',
      );
    } catch (e) {
      if (!mounted) return;
      _showMessage('Gagal memperbarui status agenda: $e');
    }
  }

  // =====================================================
  // 8. DIALOG TAMBAH AGENDA
  // =====================================================

  void _showAddActivityDialog() {
    final titleController = TextEditingController();
    final dateController = TextEditingController();
    final timeController = TextEditingController();

    String selectedCategory = 'Pribadi';

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                'Tambah Kegiatan Baru',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Nama Kegiatan / Agenda',
                        prefixIcon: const Icon(
                          Icons.title,
                          color: primary,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    TextField(
                      controller: dateController,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Tanggal Kegiatan',
                        hintText: 'Pilih tanggal',
                        prefixIcon: const Icon(
                          Icons.calendar_today,
                          color: primary,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onTap: () async {
                        final selectedDate = await showDatePicker(
                          context: dialogContext,
                          initialDate: DateTime.now(),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2100),
                        );

                        if (selectedDate != null) {
                          const days = [
                            'Senin',
                            'Selasa',
                            'Rabu',
                            'Kamis',
                            'Jumat',
                            'Sabtu',
                            'Minggu',
                          ];

                          const months = [
                            'Januari',
                            'Februari',
                            'Maret',
                            'April',
                            'Mei',
                            'Juni',
                            'Juli',
                            'Agustus',
                            'September',
                            'Oktober',
                            'November',
                            'Desember',
                          ];

                          final formatted =
                              '${days[selectedDate.weekday - 1]}, '
                              '${selectedDate.day} '
                              '${months[selectedDate.month - 1]} '
                              '${selectedDate.year}';

                          setDialogState(() {
                            dateController.text = formatted;
                          });
                        }
                      },
                    ),

                    const SizedBox(height: 16),

                    TextField(
                      controller: timeController,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Jam Kegiatan',
                        hintText: 'Pilih jam',
                        prefixIcon: const Icon(
                          Icons.access_time,
                          color: primary,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onTap: () async {
                        final selectedTime = await showTimePicker(
                          context: dialogContext,
                          initialTime: TimeOfDay.now(),
                        );

                        if (selectedTime != null) {
                          setDialogState(() {
                            timeController.text =
                                '${selectedTime.hour.toString().padLeft(2, '0')}:'
                                '${selectedTime.minute.toString().padLeft(2, '0')} WIB';
                          });
                        }
                      },
                    ),

                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: InputDecoration(
                        labelText: 'Kategori Agenda',
                        prefixIcon: const Icon(
                          Icons.category,
                          color: primary,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: [
                        'Kuliah',
                        'Tugas',
                        'Penting',
                        'Pribadi',
                      ].map((category) {
                        return DropdownMenuItem(
                          value: category,
                          child: Text(category),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedCategory = value;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),

                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (titleController.text.trim().isEmpty ||
                        dateController.text.isEmpty ||
                        timeController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Lengkapi semua data agenda.'),
                        ),
                      );
                      return;
                    }

                    final title = titleController.text.trim();
                    final date = dateController.text;
                    final time = timeController.text;
                    final category = selectedCategory;

                    final dateTime = _parseActivityDateTime(date, time);

                    if (dateTime == null ||
                        !dateTime.isAfter(DateTime.now())) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Pilih tanggal dan jam yang masih akan datang.',
                          ),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(dialogContext);

                    try {
                      await _addNewActivity(
                        title,
                        date,
                        time,
                        category,
                      );
                    } catch (e) {
                      if (!mounted) return;
                      _showMessage('Gagal menyimpan agenda: $e');
                    } finally {
                      titleController.dispose();
                      dateController.dispose();
                      timeController.dispose();
                    }
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // =====================================================
  // 9. WARNA KATEGORI
  // =====================================================

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Kuliah':
        return Colors.blue;
      case 'Tugas':
        return Colors.orange;
      case 'Penting':
        return Colors.red;
      default:
        return Colors.purple;
    }
  }

  // =====================================================
  // 10. SNACKBAR
  // =====================================================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // =====================================================
  // 12. MEMBUKA PENGATURAN
  // =====================================================

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SettingsPage(),
      ),
    );
  }

  // =====================================================
  // 13. DASHBOARD UTAMA
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final completedCount = _activities
        .where((a) => (a['is_active'] ?? 0) == 1)
        .length;

    final progress = _activities.isEmpty
        ? 0.0
        : completedCount / _activities.length;

    return Scaffold(
      backgroundColor: colors.surface,

      appBar: AppBar(
        title: const Text(
          'Daily Activity & Reminder',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_rounded),
            tooltip: 'Pengaturan',
            onPressed: _openSettings,
          ),
        ],
      ),

      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: primary),
            )
          : RefreshIndicator(
              onRefresh: _refreshActivities,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // KARTU SAPAAN DAN STATISTIK

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [primary, secondary],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: primary.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Halo, $_userName! 👋',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Berikut jadwal kegiatan dan pengingat aktifmu.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.notifications_active_rounded,
                                  color: Colors.amber,
                                  size: 32,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 20),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Selesai: $completedCount dari ${_activities.length} agenda',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '${(progress * 100).toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),

                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: LinearProgressIndicator(
                              value: progress,
                              backgroundColor: Colors.white24,
                              color: Colors.amber,
                              minHeight: 8,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    Text(
                      'Daftar Kegiatan & Agenda',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.onSurface,
                      ),
                    ),

                    const SizedBox(height: 12),

                    // DAFTAR AGENDA

                    Expanded(
                      child: _activities.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                const SizedBox(height: 100),
                                Center(
                                  child: Column(
                                    children: [
                                      const Icon(
                                        Icons.event_note_rounded,
                                        size: 65,
                                        color: Colors.grey,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Belum ada kegiatan terjadwal.',
                                        style: TextStyle(
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: _activities.length,
                              itemBuilder: (context, index) {
                                final activity = _activities[index];

                                final int id = activity['id'] as int;

                                final bool isDone =
                                    (activity['is_active'] ?? 0) == 1;

                                final String category =
                                    activity['category'] ?? 'Pribadi';

                                final String title =
                                    activity['title'] ?? '';

                                final categoryColor =
                                    _getCategoryColor(category);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [
                                      BoxShadow(
                                        color: colors.shadow.withValues(
                                          alpha: 0.04,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: CheckboxListTile(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    title: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            title,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              decoration: isDone
                                                  ? TextDecoration.lineThrough
                                                  : TextDecoration.none,
                                              color: isDone
                                                  ? colors.onSurfaceVariant
                                                  : colors.onSurface,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: categoryColor.withValues(
                                              alpha: 0.1,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            category,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: categoryColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.calendar_month_rounded,
                                            size: 14,
                                            color: primary,
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              activity['date'] ?? '',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colors.onSurfaceVariant,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Icon(
                                            Icons.access_time_rounded,
                                            size: 14,
                                            color: colors.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            activity['time'] ?? '',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    secondary: IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.redAccent,
                                      ),
                                      tooltip: 'Hapus Agenda',
                                      onPressed: () {
                                        _deleteActivity(id);
                                      },
                                    ),
                                    value: isDone,
                                    activeColor: primary,
                                    onChanged: (value) {
                                      _toggleActivity(id, value ?? false);
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),

      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        onPressed: _showAddActivityDialog,
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Tambah Agenda'),
      ),
    );
  }
}
