import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

class PhotoService {
  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  /// Uploads the file, then writes the record. Private by default (the rules also enforce this).
  Future<void> save({required Uint8List png, required String huntId, required String overlayId}) async {
    final ref = _db.collection('photos').doc();
    final path = 'photos/$_uid/${ref.id}.png';
    final file = _storage.ref(path);
    await file.putData(png, SettableMetadata(contentType: 'image/png'));
    final url = await file.getDownloadURL();
    await ref.set({
      'ownerUid': _uid, 'huntId': huntId, 'storagePath': path, 'downloadUrl': url,
      'overlayId': overlayId, 'visibility': 'private', 'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> mine() =>
      _db.collection('photos').where('ownerUid', isEqualTo: _uid).snapshots().map((s) {
        final docs = s.docs.toList();
        docs.sort((a, b) {
          final ta = a.data()['createdAt'] as Timestamp?, tb = b.data()['createdAt'] as Timestamp?;
          if (ta == null) return -1; // pending server timestamp = newest
          if (tb == null) return 1;
          return tb.compareTo(ta);
        });
        return docs;
      });

  Future<void> setVisibility(String id, String visibility) => _db.doc('photos/$id').update({'visibility': visibility});

  /// Deletes the file and the record.
  Future<void> delete(String id, String storagePath) async {
    try {
      await _storage.ref(storagePath).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
    await _db.doc('photos/$id').delete();
  }
}