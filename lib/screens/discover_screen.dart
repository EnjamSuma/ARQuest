import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/hunt.dart';
import '../services/hunt_service.dart';
import '../services/location_service.dart';
import '../services/quest_service.dart';
import 'hunt_detail_screen.dart';
import 'quest_lab_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key, this.mineOnly = false});
  final bool mineOnly;
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _hunts = HuntService();
  int? _difficulty;
  bool _busy = false;

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final loc = LocationService();
      final status = await loc.ensure();
      if (status != LocStatus.ok) { _snack(locMessage(status)); return; }
      final pos = await loc.current();
      final res = await QuestService().generate(
          templateId: 'mixed', lat: pos.latitude, lng: pos.longitude, radiusMeters: 800, difficulty: 2, clueCount: 4);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(res.ok ? 'Quest ready' : 'No quest generated'),
          content: Text(res.explanation),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
      if (res.ok && res.huntId != null && mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => HuntDetailScreen(huntId: res.huntId!)));
      }
    } catch (e) {
      debugPrint('generate failed: $e');
_snack('Generate failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final stream = widget.mineOnly ? _hunts.mine(uid) : _hunts.published();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.mineOnly ? 'My Hunts' : 'Discover Hunts', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('All'), selected: _difficulty == null, onSelected: (_) => setState(() => _difficulty = null)),
            for (final d in [1, 2, 3, 4, 5])
              ChoiceChip(label: Text('Level $d'), selected: _difficulty == d, onSelected: (_) => setState(() => _difficulty = d)),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: StreamBuilder<List<Hunt>>(
              stream: stream,
              builder: (context, snap) {
                if (snap.hasError) return const Center(child: Text('Could not load hunts. Check your connection.'));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final list = snap.data!.where((h) => _difficulty == null || h.difficulty == _difficulty).toList();
                if (list.isEmpty) return const Center(child: Text('No hunts here yet.'));
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final h = list[i];
                    return ListTile(
                      title: Text(h.title),
                      subtitle: Text('${h.clueCount} clues - Level ${h.difficulty}${h.status == 'draft' ? ' - draft' : ''}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HuntDetailScreen(huntId: h.id))),
                    );
                  },
                );
              },
            ),
          ),
          if (!widget.mineOnly)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _generate,
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                label: const Text('Generate a quest for my area'),
              ),
            ),
            if (!widget.mineOnly)
  TextButton(
    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QuestLabScreen())),
    child: const Text('Quest Lab (vary the AI inputs)'),
  ),
        ]),
      ),
    );
  }
}
