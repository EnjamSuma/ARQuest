import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../models/hunt.dart';

class HuntService {
  final _db = FirebaseFirestore.instance;

  Stream<List<Hunt>> published() => _db.collection('hunts').where('status', isEqualTo: 'published')
      .snapshots().map((s) => s.docs.map(Hunt.fromDoc).toList());

  Stream<List<Hunt>> mine(String uid) => _db.collection('hunts').where('ownerUid', isEqualTo: uid)
      .snapshots().map((s) => s.docs.map(Hunt.fromDoc).toList());

  Stream<Hunt?> hunt(String id) => _db.doc('hunts/$id').snapshots().map((d) => d.exists ? Hunt.fromDoc(d) : null);

  Future<List<Clue>> clues(String huntId) async {
    final s = await _db.collection('hunts/$huntId/clues').orderBy('order').get();
    return s.docs.map(Clue.fromDoc).toList();
  }

  Future<String> createDraft({
    required String uid, required String title, required String description, required int difficulty,
    required double centerLat, required double centerLng, required double radiusMeters, required List<Clue> clues,
  }) async {
    final ref = _db.collection('hunts').doc();
    final batch = _db.batch();
    batch.set(ref, {
      'ownerUid': uid, 'title': title, 'description': description, 'difficulty': difficulty,
      'status': 'draft', 'centerLat': centerLat, 'centerLng': centerLng, 'radiusMeters': radiusMeters,
      'clueCount': clues.length, 'source': 'manual',
      'createdAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp(),
    });
    for (final c in clues) {
      batch.set(ref.collection('clues').doc(), c.toMap());
    }
    await batch.commit();
    return ref.id;
  }

  Future<void> publish(String huntId) async {
    await FirebaseFunctions.instance.httpsCallable('publishHunt').call({'huntId': huntId});
  }

  /// Creates the initial progress document (rules force the initial values).
  Future<void> startHunt(String uid, String huntId) async {
    final ref = _db.doc('progress/${uid}_$huntId');
    final snap = await ref.get();
    if (snap.exists) return;
    await ref.set({
      'uid': uid, 'huntId': huntId, 'currentClueIndex': 0, 'completedClueIds': <String>[],
      'score': 0, 'status': 'active',
      'startedAt': FieldValue.serverTimestamp(), 'lastEventAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> progress(String uid, String huntId) =>
      _db.doc('progress/${uid}_$huntId').snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> leaderboard(String huntId, {int limit = 20}) =>
      _db.collection('leaderboards/$huntId/entries')
          .orderBy('score', descending: true).orderBy('durationSeconds').limit(limit).snapshots();
}
