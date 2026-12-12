import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'photo_gallery_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _auth = AuthService();
  late final _name = TextEditingController(text: _auth.user?.displayName ?? '');

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final n = _name.text.trim();
    if (n.isEmpty || n.length > 30) {
      _snack('Name must be 1-30 characters.');
      return;
    }
    try {
      await _auth.updateName(n);
      _snack('Saved.');
    } catch (_) {
      _snack('Could not save. Check your connection.');
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
            'This removes your profile and account. It cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _auth.deleteAccount();
    } on FirebaseAuthException catch (e) {
      _snack(e.code == 'requires-recent-login'
          ? 'Please sign out, sign in again, then retry.'
          : (e.message ?? e.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Profile', style: Theme.of(context).textTheme.headlineSmall),
        Text(_auth.user?.email ?? ''),
        const SizedBox(height: 16),
        TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Display name')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _save, child: const Text('Save')),
        const SizedBox(height: 24),
        // TODO(F1): preferences (difficulty, radius, location sharing, photo visibility default).
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PhotoGalleryScreen()),
          ),
          child: const Text('My AR photos'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _auth.signOut, child: const Text('Sign out')),
        TextButton(onPressed: _delete, child: const Text('Delete account')),
      ]),
    );
  }
}
