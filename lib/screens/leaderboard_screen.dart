import 'package:flutter/material.dart';
import '../services/hunt_service.dart';

class LeaderboardScreen extends StatelessWidget {
  LeaderboardScreen({super.key, required this.huntId});
  final String huntId;
  final _svc = HuntService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Leaderboard')),
      body: StreamBuilder(
        stream: _svc.leaderboard(huntId),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Could not load the leaderboard.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('No scores yet. Be the first!'));
          // Competition ranking: equal score AND equal duration share a rank.
          var rank = 0;
          int? lastScore, lastDur;
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final d = docs[i].data();
              final score = (d['score'] as num).toInt(), dur = (d['durationSeconds'] as num).toInt();
              if (score != lastScore || dur != lastDur) rank = i + 1;
              lastScore = score;
              lastDur = dur;
              return ListTile(
                leading: CircleAvatar(child: Text('$rank')),
                title: Text(d['displayName'] as String),
                subtitle: Text('${dur ~/ 60}m ${dur % 60}s'),
                trailing: Text('$score', style: Theme.of(context).textTheme.titleMedium),
              );
            },
          );
        },
      ),
    );
  }
}
