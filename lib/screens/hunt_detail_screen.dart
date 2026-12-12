import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/hunt.dart';
import '../services/hunt_service.dart';
import 'active_hunt_screen.dart';
import 'leaderboard_screen.dart';

class HuntDetailScreen extends StatelessWidget {
  HuntDetailScreen({super.key, required this.huntId});
  final String huntId;
  final _svc = HuntService();

  Future<void> _start(BuildContext context, Hunt h) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      await _svc.startHunt(uid, h.id);
      FirebaseAnalytics.instance
          .logEvent(name: 'hunt_started', parameters: {'hunt_id': h.id, 'difficulty': h.difficulty})
          .catchError((_) {});
      if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => ActiveHuntScreen(hunt: h)));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not start the hunt. Check your connection.')));
    }
  }

  Future<void> _publish(BuildContext context, Hunt h) async {
    try {
      await _svc.publish(h.id);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Published.')));
    } on FirebaseFunctionsException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Could not publish.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hunt'),
        actions: [
          if (kDebugMode)
            IconButton(
              icon: const Icon(Icons.bug_report),
              tooltip: 'Test crash (debug only)',
              onPressed: () => FirebaseCrashlytics.instance.crash(),
            ),
        ],
      ),
      body: StreamBuilder<Hunt?>(
        stream: _svc.hunt(huntId),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Could not load this hunt.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final h = snap.data;
          if (h == null) return const Center(child: Text('This hunt no longer exists.'));
          final center = LatLng(h.centerLat, h.centerLng);
          return ListView(padding: const EdgeInsets.all(16), children: [
            SizedBox(
              height: 200,
              child: FlutterMap(
                options: MapOptions(initialCenter: center, initialZoom: 15),
                children: [
                  TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'edu.arquest.app'),
                  CircleLayer(circles: [CircleMarker(point: center, radius: h.radiusMeters, useRadiusInMeter: true, color: Colors.teal.withValues(alpha: 0.2), borderColor: Colors.teal, borderStrokeWidth: 2)]),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(h.title, style: Theme.of(context).textTheme.headlineSmall),
            Text('${h.clueCount} clues - Level ${h.difficulty} - ${h.status}'),
            if (h.description.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(h.description)),
            const SizedBox(height: 8),
            Text('Top players', style: Theme.of(context).textTheme.titleMedium),
            StreamBuilder(
              stream: _svc.leaderboard(h.id, limit: 3),
              builder: (context, lb) {
                if (!lb.hasData || lb.data!.docs.isEmpty) return const Text('No scores yet.');
                return Column(children: [
                  for (final d in lb.data!.docs) ListTile(dense: true, title: Text(d['displayName'] as String), trailing: Text('${d['score']}')),
                ]);
              },
            ),
            TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LeaderboardScreen(huntId: h.id))), child: const Text('Full leaderboard')),
            const SizedBox(height: 8),
            FilledButton(onPressed: () => _start(context, h), child: const Text('Start hunt')),
            if (h.ownerUid == uid && h.status == 'draft')
              Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton(onPressed: () => _publish(context, h), child: const Text('Validate and publish'))),
          ]);
        },
      ),
    );
  }
}