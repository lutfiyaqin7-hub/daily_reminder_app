
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'login_page.dart';
import '../services/theme_service.dart';
import '../notification_helper.dart';
import '../database_helper.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final AuthService _authService = AuthService();

  bool _notificationEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadNotificationPreference();
  }

  Future<void> _loadNotificationPreference() async {
    final enabled = await NotificationHelper.isEnabled;
    if (mounted) setState(() => _notificationEnabled = enabled);
  }

  Future<void> _setNotificationPreference(bool enabled) async {
    try {
      if (enabled) {
      final granted = await NotificationHelper.requestPermission();
      if (!granted) {
        _showMessage('Izin notifikasi belum diberikan. Aktifkan melalui pengaturan perangkat.');
        return;
      }
      await NotificationHelper.requestExactAlarmPermission();
      await NotificationHelper.setEnabled(true);
      final uid = AuthService().currentUser?.uid;
      if (uid != null) {
        final rows = await DatabaseHelper.instance.getActivities(uid);
        for (final row in rows) {
          if ((row['is_active'] ?? 0) == 1) continue;
          final id = row['id'] as int;
          final dateParts = (row['date'] as String).split(',');
          if (dateParts.length < 2) continue;
          final parts = dateParts[1].trim().split(RegExp(r'\s+'));
          if (parts.length != 3) continue;
          const months = {'Januari':1,'Februari':2,'Maret':3,'April':4,'Mei':5,'Juni':6,'Juli':7,'Agustus':8,'September':9,'Oktober':10,'November':11,'Desember':12};
          final month = months[parts[1]];
          if (month == null) continue;
          final time = (row['time'] as String).split(' ').first.split(':');
          if (time.length != 2) continue;
          final scheduled = DateTime(int.parse(parts[2]), month, int.parse(parts[0]), int.parse(time[0]), int.parse(time[1]));
          if (scheduled.isAfter(DateTime.now())) {
            await NotificationHelper.scheduleNotification(id: id, title: 'Pengingat Agenda', body: '${row['title']} akan dimulai sekarang.', scheduledDate: scheduled);
          }
        }
      }
      } else {
        await NotificationHelper.setEnabled(false);
      }
      if (mounted) setState(() => _notificationEnabled = enabled);
      _showMessage(enabled ? 'Pengingat agenda diaktifkan.' : 'Pengingat agenda dinonaktifkan.');
    } catch (e) {
      _showMessage('Pengaturan notifikasi gagal diperbarui: $e');
    }
  }

  static const Color primary = Color(0xFF4F46E5);
  Color get background => Theme.of(context).colorScheme.surface;

  String get userName {
    final user = _authService.currentUser;

    if (user == null) return 'Pengguna';

    return user.displayName?.isNotEmpty == true
        ? user.displayName!
        : user.email?.split('@').first ?? 'Pengguna';
  }

  String get userEmail {
    return _authService.currentUser?.email ?? '-';
  }

  // LOGOUT
  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi Logout'),
        content: const Text(
          'Apakah kamu yakin ingin keluar dari akun?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _authService.logout();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginPage(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage('Gagal logout. Silakan coba lagi.');
    }
  }

  // SNACKBAR
  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // PROFIL
  void _showProfile() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Text('Profil Pengguna'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 40,
              backgroundColor: Color(0xFFE0E7FF),
              child: Icon(
                Icons.person,
                size: 45,
                color: primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              userName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              userEmail,
              style: const TextStyle(
                color: Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  // TENTANG APLIKASI
  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'Daily Activity & Reminder',
      applicationVersion: '1.0.0',
      applicationIcon: const Icon(
        Icons.event_note_rounded,
        color: primary,
        size: 40,
      ),
      applicationLegalese: '© 2026 Daily Activity & Reminder',
      children: const [
        SizedBox(height: 12),
        Text(
          'Aplikasi pengelola kegiatan dan agenda harian '
          'yang membantu pengguna mengatur jadwal, '
          'mencatat aktivitas, dan mengelola pengingat.',
        ),
      ],
    );
  }

  // KOMPONEN MENU
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 22,
        bottom: 10,
      ),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _buildMenu({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color iconColor = primary,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(15),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 5,
        ),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: iconColor,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
          ),
        ),
        trailing: trailing ??
            const Icon(
              Icons.chevron_right,
              color: Colors.grey,
            ),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          'Pengaturan',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),

      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [

          // KARTU PROFIL

          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  primary,
                  Color(0xFF818CF8),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.person,
                    size: 35,
                    color: primary,
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        userEmail,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _showProfile,
                  icon: const Icon(
                    Icons.edit,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),

          // AKUN

          _buildSectionTitle('AKUN'),

          _buildMenu(
            icon: Icons.person_outline,
            title: 'Profil Pengguna',
            subtitle: 'Lihat informasi akun',
            onTap: _showProfile,
          ),

          // PREFERENSI

          _buildSectionTitle('PREFERENSI'),

          _buildMenu(
            icon: Icons.notifications_active_outlined,
            title: 'Notifikasi',
            subtitle: 'Aktifkan pengingat agenda',
            trailing: Switch(
              value: _notificationEnabled,
              activeThumbColor: primary,
              onChanged: _setNotificationPreference,
            ),
            onTap: () => _setNotificationPreference(!_notificationEnabled),
          ),

_buildMenu(
  icon: Icons.dark_mode_outlined,
  title: 'Mode Gelap',
  subtitle: 'Pengaturan tampilan aplikasi',
  trailing: ValueListenableBuilder<ThemeMode>(
    valueListenable: themeModeNotifier,
    builder: (context, mode, child) {
      return Switch(
        value: mode == ThemeMode.dark,
        activeThumbColor: primary,
        onChanged: (value) async {
          await changeTheme(value);

          if (!mounted) return;

          _showMessage(
            value
                ? 'Mode gelap berhasil diaktifkan.'
                : 'Mode terang berhasil diaktifkan.',
          );
        },
      );
    },
  ),
  onTap: () async {
    final isDark = themeModeNotifier.value != ThemeMode.dark;
    await changeTheme(isDark);
  },
),

          // INFORMASI

          _buildSectionTitle('INFORMASI'),

          _buildMenu(
            icon: Icons.info_outline,
            title: 'Tentang Aplikasi',
            subtitle: 'Informasi aplikasi dan versi',
            onTap: _showAbout,
          ),

          // LOGOUT

          _buildSectionTitle('LAINNYA'),

          _buildMenu(
            icon: Icons.logout,
            title: 'Logout',
            subtitle: 'Keluar dari akun pengguna',
            iconColor: Colors.red,
            onTap: _logout,
          ),

          const SizedBox(height: 25),

          const Center(
            child: Text(
              'Daily Activity & Reminder',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
          ),

          const SizedBox(height: 5),

          const Center(
            child: Text(
              'Version 1.0.0',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
