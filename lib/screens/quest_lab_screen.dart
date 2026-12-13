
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
  double? _gpsAccuracy;

  Future<void> _run() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _gpsAccuracy = null;
    });

    try {
      final loc = LocationService();
      final s = await loc.ensure();

      if (!mounted) return;

      if (s != LocStatus.ok) {
        setState(() => _error = locMessage(s));
        return;
      }

      // Obtain a fresh GPS reading for each request.
      final pos = await loc.current().timeout(
        const Duration(seconds: 15),
      );

      if (!mounted) return;

      setState(() => _gpsAccuracy = pos.accuracy);

      // Prevent generation using unreliable coordinates.
      if (!pos.accuracy.isFinite ||
          pos.accuracy < 0 ||
          pos.accuracy > 30) {
        setState(() {
          _error = 'GPS accuracy is too low. '
              'Wait in a safe, open area and try again.';
        });
        return;
      }

      final r = await QuestService().generate(
        templateId: _template,
        lat: pos.latitude,
        lng: pos.longitude,
        radiusMeters: _radius,
        difficulty: _difficulty,
        clueCount: _clues,
        gpsAccuracy: pos.accuracy,
      );

      if (!mounted) return;

      setState(() => _result = r);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Could not generate a quest. '
            'Check your GPS and network connection, '
            'then try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final accuracy = _gpsAccuracy;

    final failures =
        (r?.report?['failures'] as List?)?.cast<dynamic>() ??
            const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quest Lab'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Change the inputs, run the generator, '
            'and compare the validator report.',
          ),

          const SizedBox(height: 12),

          DropdownButton<String>(
            value: _template,
            isExpanded: true,
            items: [
              for (final t in [
                'mixed',
                'landmark_trail',
                'sign_hunt',
                'photo_and_find',
              ])
                DropdownMenuItem(
                  value: t,
                  child: Text(t),
                ),
            ],
            onChanged: _busy
                ? null
                : (v) => setState(() => _template = v!),
          ),

          Text('Radius: ${_radius.round()} m'),

          Slider(
            value: _radius,
            min: 200,
            max: 2000,
            divisions: 18,
            onChanged: _busy
                ? null
                : (v) => setState(() => _radius = v),
          ),

          Text('Requested difficulty: $_difficulty'),

          Slider(
            value: _difficulty.toDouble(),
            min: 1,
            max: 5,
            divisions: 4,
            onChanged: _busy
                ? null
                : (v) =>
                    setState(() => _difficulty = v.round()),
          ),

          Text('Clues: $_clues'),

          Slider(
            value: _clues.toDouble(),
            min: 2,
            max: 8,
            divisions: 6,
            onChanged: _busy
                ? null
                : (v) =>
                    setState(() => _clues = v.round()),
          ),

          // GPS quality feedback.
          if (accuracy != null && accuracy.isFinite)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GPS accuracy: '
                      '${accuracy.toStringAsFixed(1)} m',
                    ),

                    if (accuracy >= 0 && accuracy <= 20)
                      const Text('GPS quality: Reliable')
                    else if (accuracy > 20 && accuracy <= 30)
                      const Text(
                        'GPS quality: Moderate noise. '
                        'Conservative adaptation requested.',
                      )
                    else
                      Text(
                        'GPS quality: Unreliable. '
                        'Generation paused.',
                        style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .error,
                        ),
                      ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 8),

          FilledButton(
            onPressed: _busy ? null : _run,
            child: Text(
              _busy
                  ? 'Checking GPS and generating...'
                  : _error != null
                      ? 'Retry generator'
                      : 'Run generator',
            ),
          ),

          const SizedBox(height: 16),

          if (_error != null)
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),

          if (r != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.ok
                          ? 'Quest generated'
                          : 'Abstained (no quest returned)',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium,
                    ),

                    const SizedBox(height: 8),

                    Text(r.explanation),

                    if (r.adaptedDifficulty != null) ...[
                      const Divider(),

                      Text(
                        'Requested difficulty: $_difficulty',
                      ),

                      Text(
                        'Adapted difficulty: '
                        '${r.adaptedDifficulty}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],

                    if (r.adaptationReason != null)
                      Text(
                        'Adaptation reason: '
                        '${r.adaptationReason}',
                      ),

                    if (!r.ok)
                      Text('Reason code: ${r.reason}'),

                    if (r.report != null) ...[
                      const Divider(),

                      Text(
                        'Solvable: '
                        '${r.report!['solvable']}',
                      ),

                      Text(
                        'Prohibited-location hits: '
                        '${r.report!['prohibitedHit']}',
                      ),

                      if (failures.isNotEmpty)
                        Text(
                          'Failures: ${failures.join(', ')}',
                        ),
                    ],

                    if (r.ok && r.huntId != null)
                      TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HuntDetailScreen(
                              huntId: r.huntId!,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Open generated hunt',
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
