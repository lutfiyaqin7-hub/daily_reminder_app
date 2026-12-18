import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../database_helper.dart';

/// SQLite menjadi penyimpanan utama offline; Firestore menjadi salinan online.
class FirestoreSyncService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static Future<void> syncCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final database = DatabaseHelper.instance;
    final collection = _firestore
        .collection('users')
        .doc(user.uid)
        .collection('activities');

    var localRows = await database.getActivities(user.uid);
    var remote = await collection.get();
    final initialSyncCompleted =
        await database.hasCompletedInitialSync(user.uid);

    // Sinkronisasi pertama harus menggabungkan data dari kedua sisi.
    // Jangan menghapus dokumen cloud hanya karena perangkat ini baru memiliki
    // sebagian agenda lokal. Restore juga menghindari duplikasi berdasarkan ID cloud.
    if (!initialSyncCompleted) {
      for (final document in remote.docs) {
        await database.restoreActivityFromCloud(
          user.uid,
          document.data(),
          cloudId: document.id,
        );
      }
      localRows = await database.getActivities(user.uid);
      remote = await collection.get();
    }

    String documentId(Map<String, dynamic> row) {
      final cloudId = row['cloud_id']?.toString();
      return cloudId == null || cloudId.isEmpty
          ? row['id'].toString()
          : cloudId;
    }

    final localCloudIds = localRows.map(documentId).toSet();
    final batch = _firestore.batch();

    // Setelah sinkronisasi awal selesai, hapus dokumen yang memang sudah
    // dihapus secara lokal. Pada sinkronisasi pertama, data kedua sisi digabung.
    if (initialSyncCompleted) {
      for (final document in remote.docs) {
        if (!localCloudIds.contains(document.id)) {
          batch.delete(document.reference);
        }
      }
    }

    for (final row in localRows) {
      final ref = collection.doc(documentId(row));
      final data = Map<String, dynamic>.from(row)
        ..remove('user_id')
        ..remove('cloud_id')
        ..['local_id'] = row['id']
        ..['synced_at'] = FieldValue.serverTimestamp();
      batch.set(ref, data, SetOptions(merge: true));
    }

    if (remote.docs.isNotEmpty || localRows.isNotEmpty) {
      await batch.commit();
    }
    await database.markInitialSyncCompleted(user.uid);
  }
}
