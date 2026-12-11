import 'package:flutter/material.dart';
import '../services/location_service.dart';
import '../services/quest_service.dart';
import 'hunt_detail_screen.dart';

class QuestLabScreen extends StatefulWidget {
  const QuestLabScreen({super.key});
  @override
  State<QuestLabScreen> createState() => _QuestLabScreenState();
}

class _QuestLabScreenState extends State<QuestLabScreen> {
  String _template = 'mixed';
  double _radius = 800;
  int _difficulty = 2;
  int _clues = 4;
  bool _busy = false;
  QuestResult? _result;
  String? _error;

  Future<void> _run() async {
    setState(() { _busy = true; _error = null; _result = null; });
    try {
      final loc = LocationService();
      final s = await loc.ensure();
      if (s != LocStatus.ok) {
        setState(() => _error = locMessage(s));
        return;
      }
      final pos = await loc.current();
      final r = await QuestService().generate(
        templateId: _template, lat: pos.latitude, lng: pos.longitude,
        radiusMeters: _radius, difficulty: _difficulty, clueCount: _clues,
      );
      setState(() => _result = r);
    } catch (e) {
      setState(() => _error = 'Generator call failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final failures = (r?.report?['failures'] as List?)?.cast<dynamic>() ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Quest Lab')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Change the inputs, run the generator, and compare the validator report.'),
        const SizedBox(height: 12),
        DropdownButton<String>(
          value: _template,
          isExpanded: true,
          items: [
  for (final t in ['mixed', 'landmark_trail', 'sign_hunt', 'photo_and_find'])
    DropdownMenuItem(value: t, child: Text(t)),
],
          onChanged: (v) => setState(() => _template = v!),
        ),
        Text('Radius: ${_radius.round()} m'),
        Slider(value: _radius, min: 200, max: 2000, divisions: 18, onChanged: (v) => setState(() => _radius = v)),
        Text('Difficulty: $_difficulty'),
        Slider(value: _difficulty.toDouble(), min: 1, max: 5, divisions: 4, onChanged: (v) => setState(() => _difficulty = v.round())),
        Text('Clues: $_clues'),
        Slider(value: _clues.toDouble(), min: 2, max: 8, divisions: 6, onChanged: (v) => setState(() => _clues = v.round())),
        FilledButton(onPressed: _busy ? null : _run, child: Text(_busy ? 'Running...' : 'Run generator')),
        const SizedBox(height: 16),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (r != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.ok ? 'Quest generated' : 'Abstained (no unsafe output)', style: Theme.of(context).textTheme.titleMedium),
                Text(r.explanation),
                if (!r.ok) Text('Reason code: ${r.reason}'),
                if (r.report != null) ...[
                  Text('Solvable: ${r.report!['solvable']}'),
                  Text('Prohibited-location hits: ${r.report!['prohibitedHit']}'),
                  if (failures.isNotEmpty) Text('Failures: ${failures.join(', ')}'),
                ],
                if (r.ok && r.huntId != null)
                  TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HuntDetailScreen(huntId: r.huntId!))),
                    child: const Text('Open generated hunt'),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}