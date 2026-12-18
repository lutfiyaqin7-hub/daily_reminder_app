import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Database? _database;

  DatabaseHelper._init();

  // =====================================================
  // 1. DATABASE INSTANCE
  // =====================================================

  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDB('daily_reminder.db');

    return _database!;
  }

  // =====================================================
  // 2. MEMBUAT DATABASE
  // =====================================================

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 6,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  // =====================================================
  // 3. MEMBUAT TABEL ACTIVITIES
  // =====================================================

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE activities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        cloud_id TEXT,
        title TEXT NOT NULL,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'Pribadi',
        is_active INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_activities_user_id
      ON activities(user_id)
    ''');
    await db.execute('''
      CREATE TABLE sync_state (
        user_id TEXT PRIMARY KEY,
        initial_sync_completed INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  // =====================================================
  // 4. MIGRASI DATABASE
  // =====================================================

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        ALTER TABLE activities
        ADD COLUMN category TEXT NOT NULL DEFAULT 'Kuliah'
      ''');
    }

    if (oldVersion < 3) {
      await db.execute('''
        ALTER TABLE activities
        ADD COLUMN user_id TEXT
      ''');

      // Data lama tidak memiliki pemilik akun. Jangan menghapusnya otomatis;
      // user_id dibiarkan NULL sehingga tidak tercampur dengan akun mana pun.
      // Semua agenda baru wajib memiliki user_id.

    }

    if (oldVersion < 4) {
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_activities_user_id
        ON activities(user_id)
      ''');
    }

    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_state (
          user_id TEXT PRIMARY KEY,
          initial_sync_completed INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }

    if (oldVersion < 6) {
      await db.execute('ALTER TABLE activities ADD COLUMN cloud_id TEXT');
    }
  }

  // =====================================================
  // 5. MENAMBAHKAN AGENDA
  // =====================================================

  Future<int> insertActivity(String userId, Map<String, dynamic> row) async {
    final db = await database;

    if (userId.isEmpty) {
      throw Exception('User ID tidak ditemukan.');
    }

    return await db.insert('activities', {
      ...row,
      'user_id': userId,
    }, conflictAlgorithm: ConflictAlgorithm.abort);
  }

  // =====================================================
  // 6. MENGAMBIL AGENDA BERDASARKAN USER ID
  // =====================================================

  Future<List<Map<String, dynamic>>> getActivities(String userId) async {
    final db = await database;

    if (userId.isEmpty) {
      return [];
    }

    return await db.query(
      'activities',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'id DESC',
    );
  }

  // =====================================================
  // 7. MENGHAPUS AGENDA
  // =====================================================

  Future<int> deleteActivity(int id, String userId) async {
    final db = await database;

    return await db.delete(
      'activities',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  // =====================================================
  // 8. MENGUBAH STATUS AGENDA
  // =====================================================

  Future<int> updateActivity(int id, int isActive, String userId) async {
    final db = await database;

    return await db.update(
      'activities',
      {'is_active': isActive},
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  // =====================================================
  // 9. MENGHITUNG JUMLAH AGENDA
  // =====================================================

  Future<int> countActivities(String userId) async {
    final db = await database;

    final result = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM activities WHERE user_id = ?',
      [userId],
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }


  /// Memulihkan satu agenda dari Firestore tanpa menimpa agenda lokal lain.
  Future<void> restoreActivityFromCloud(
    String userId,
    Map<String, dynamic> activity, {
    required String cloudId,
  }) async {
    final db = await database;
    if (userId.isEmpty || cloudId.isEmpty) return;

    // Jangan memasukkan ulang dokumen cloud yang sudah pernah dipulihkan.
    final existingCloudRow = await db.query(
      'activities',
      columns: ['id'],
      where: 'user_id = ? AND cloud_id = ?',
      whereArgs: [userId, cloudId],
      limit: 1,
    );
    if (existingCloudRow.isNotEmpty) return;

    final remoteLocalId = activity['local_id'];
    final requestedId = remoteLocalId is num ? remoteLocalId.toInt() : null;
    int? safeLocalId;

    if (requestedId != null && requestedId > 0) {
      // ID SQLite dapat bertabrakan dengan agenda lokal yang dibuat di perangkat
      // ini. Dalam kondisi itu biarkan SQLite membuat ID baru.
      final collision = await db.query(
        'activities',
        columns: ['id', 'user_id', 'cloud_id'],
        where: 'id = ?',
        whereArgs: [requestedId],
        limit: 1,
      );
      if (collision.isEmpty) {
        safeLocalId = requestedId;
      } else if (collision.first['user_id'] == userId &&
          (collision.first['cloud_id'] == null ||
              collision.first['cloud_id'] == cloudId)) {
        // Kemungkinan agenda yang sama sudah tersimpan lokal sebelum proses
        // sinkronisasi pertama. Kaitkan ID cloud tanpa menimpa isi lokalnya.
        await db.update(
          'activities',
          {'cloud_id': cloudId},
          where: 'id = ? AND user_id = ?',
          whereArgs: [requestedId, userId],
        );
        return;
      }
    }

    final values = <String, Object?>{
      'user_id': userId,
      'cloud_id': cloudId,
      'title': activity['title']?.toString() ?? 'Agenda',
      'date': activity['date']?.toString() ?? '',
      'time': activity['time']?.toString() ?? '',
      'category': activity['category']?.toString() ?? 'Pribadi',
      'is_active': (activity['is_active'] as num?)?.toInt() ?? 0,
    };
    if (safeLocalId != null) values['id'] = safeLocalId;

    await db.insert('activities', values);
  }


  /// Menandai bahwa proses pemulihan awal cloud untuk akun ini sudah selesai.
  /// Penanda ini mencegah agenda yang sengaja dihapus (termasuk agenda terakhir)
  /// diunduh kembali pada sinkronisasi berikutnya.
  Future<bool> hasCompletedInitialSync(String userId) async {
    if (userId.isEmpty) return false;
    final db = await database;
    final rows = await db.query(
      'sync_state',
      columns: ['initial_sync_completed'],
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    return rows.isNotEmpty && rows.first['initial_sync_completed'] == 1;
  }

  Future<void> markInitialSyncCompleted(String userId) async {
    if (userId.isEmpty) return;
    final db = await database;
    await db.insert(
      'sync_state',
      {'user_id': userId, 'initial_sync_completed': 1},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // =====================================================
  // 10. MENUTUP DATABASE
  // =====================================================

  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
