import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  User? get user => _auth.currentUser;

  Future<void> signIn(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> register(String name, String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    await cred.user!.updateDisplayName(name);
    await _db.doc('users/${cred.user!.uid}').set({
      'displayName': name,
      'createdAt': FieldValue.serverTimestamp(),
      'prefs': {'difficulty': 2, 'radiusMeters': 800, 'locationSharing': false, 'photoVisibilityDefault': 'private'},
    });
  }

  Future<void> updateName(String name) async {
    await _auth.currentUser!.updateDisplayName(name);
    await _db.doc('users/${_auth.currentUser!.uid}').set({'displayName': name}, SetOptions(merge: true));
  }

  Future<void> signOut() => _auth.signOut();

  /// Deletes the user's profile document and the auth account (may require a recent sign-in).
  Future<void> deleteAccount() async {
    final u = _auth.currentUser!;
    await _db.doc('users/${u.uid}').delete();
    await u.delete();
  }
}
