import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/hunt.dart';
import '../services/hunt_service.dart';
import 'leaderboard_screen.dart';
import 'photo_capture_screen.dart';

class HuntCompleteScreen extends StatelessWidget {
  HuntCompleteScreen({super.key, required this.hunt});
  final Hunt hunt;
  final _svc = HuntService();

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Hunt complete'), automaticallyImplyLeading: false),
      body: StreamBuilder(
        stream: _svc.progress(uid, hunt.id),
        builder: (context, snap) {
          final p = snap.data?.data();
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Text(hunt.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Text('${p?['score'] ?? '-'}', style: Theme.of(context).textTheme.displayMedium),
              const Text('points'),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => PhotoCaptureScreen(hunt: hunt)),
                  ),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Take AR photo'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => LeaderboardScreen(huntId: hunt.id)),
                  ),
                  child: const Text('View leaderboard'),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
                child: const Text('Back to Discover'),
              ),
            ]),
          );
        },
      ),
    );
  }
}