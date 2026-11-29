import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../local_store.dart';

class FirestoreStorageBackend implements StorageBackend {
  static const String _sessionKey = 'campus_find_session_user_id';
  static const String _demoSeedKey = 'campus_find_demo_seeded';
  static const String _reportsKey = 'campus_find_reports';
  static const Map<String, String> _collections = <String, String>{
    'campus_find_users': 'users',
    'campus_find_reports': 'reports',
    'campus_find_report_audit': 'reportAudit',
    'campus_find_claims': 'claims',
    'campus_find_claim_notifications': 'claimNotifications',
  };
  static const Map<String, String> _stringDocuments = <String, String>{
    _sessionKey: 'session',
    _demoSeedKey: 'demoSeed',
  };

  CollectionReference<Map<String, dynamic>> _collection(String key) {
    final name = _collections[key];
    if (name == null) {
      throw StateError('No Firebase collection is mapped to "$key".');
    }
    return FirebaseFirestore.instance.collection(name);
  }

  DocumentReference<Map<String, dynamic>> _stringDocument(String key) {
    final name = _stringDocuments[key];
    if (name == null) {
      throw StateError('No Firebase document is mapped to "$key".');
    }
    return FirebaseFirestore.instance.collection('appState').doc(name);
  }

  String _stringField(String key) =>
      key == _sessionKey ? 'userId' : 'seeded';

  @override
  Future<String?> readString(String key) async {
    final snapshot = await _stringDocument(key).get();
    return snapshot.data()?[_stringField(key)] as String?;
  }

  @override
  Future<void> writeString(String key, String value) async {
    await _stringDocument(key).set(<String, dynamic>{_stringField(key): value});
  }

  @override
  Future<void> remove(String key) async {
    await _stringDocument(key).delete();
  }

  String _photoExtension(String? name) {
    final normalized = (name ?? '').toLowerCase();
    for (final extension in <String>['jpg', 'jpeg', 'png', 'webp']) {
      if (normalized.endsWith('.$extension')) return extension;
    }
    return 'jpg';
  }

  String _photoContentType(String extension) => switch (extension) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  Future<void> _deleteReportPhotos(String reportId) async {
    final folder = FirebaseStorage.instance.ref().child('reports/$reportId');
    final listing = await folder.listAll();
    for (final item in listing.items) {
      await item.delete();
    }
  }

  Future<void> _prepareReportPhotos(
    Map<String, dynamic> record,
    String? previousUrl,
  ) async {
    final id = record['id'] as String;
    final encoded = record['photoBytes'] as String?;
    final hasNewPhoto = encoded != null && encoded.isNotEmpty;
    final currentUrl = record['photoUrl'] as String?;

    if (!hasNewPhoto) {
      final wasCleared =
          previousUrl != null &&
          previousUrl.isNotEmpty &&
          (currentUrl == null || currentUrl.isEmpty);
      if (wasCleared) await _deleteReportPhotos(id);
      record.remove('photoBytes');
      return;
    }

    await _deleteReportPhotos(id);
    final extension = _photoExtension(record['photoName'] as String?);
    final reference = FirebaseStorage.instance
        .ref()
        .child('reports/$id/photo.$extension');
    await reference.putData(
      base64Decode(encoded),
      SettableMetadata(contentType: _photoContentType(extension)),
    );
    record['photoUrl'] = await reference.getDownloadURL();
    record.remove('photoBytes');
  }

  Future<void> _hydrateReportPhotos(List<Map<String, dynamic>> records) async {
    for (final record in records) {
      final url = record['photoUrl'] as String?;
      if (url == null || url.isEmpty) continue;
      try {
        final bytes = await FirebaseStorage.instance.refFromURL(url).getData();
        record['photoBytes'] = bytes == null ? null : base64Encode(bytes);
      } catch (_) {
        record['photoBytes'] = null;
      }
    }
  }

  @override
  Future<List<Map<String, dynamic>>> readRecords(String key) async {
    final snapshot = await _collection(key).get();
    final records = snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();
    if (key == _reportsKey) await _hydrateReportPhotos(records);
    return records;
  }

  @override
  Future<void> writeRecords(String key, List<Map<String, dynamic>> records) async {
    final collection = _collection(key);
    final incomingIds = <String>{};
    for (final record in records) {
      final id = record['id'];
      if (id is! String || id.trim().isEmpty) {
        throw StateError('Every Firebase record must have a non-empty id.');
      }
      incomingIds.add(id);
    }

    final existing = await collection.get();
    final previousUrls = <String, String?>{
      for (final doc in existing.docs) doc.id: doc.data()['photoUrl'] as String?,
    };
    if (key == _reportsKey) {
      for (final record in records) {
        final id = record['id'] as String;
        await _prepareReportPhotos(record, previousUrls[id]);
      }
    }

    final batch = FirebaseFirestore.instance.batch();
    for (final doc in existing.docs) {
      if (!incomingIds.contains(doc.id)) {
        final previousUrl = doc.data()['photoUrl'] as String?;
        if (key == _reportsKey &&
            previousUrl != null &&
            previousUrl.isNotEmpty) {
          await _deleteReportPhotos(doc.id);
        }
        batch.delete(doc.reference);
      }
    }
    for (final record in records) {
      final data = Map<String, dynamic>.from(record)..remove('id');
      batch.set(collection.doc(record['id'] as String), data);
    }
    await batch.commit();
  }
}
