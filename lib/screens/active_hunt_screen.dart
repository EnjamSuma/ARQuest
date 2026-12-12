import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../config.dart';
import '../models/hunt.dart';
import '../services/completion_service.dart';
import '../services/hunt_service.dart';
import '../services/location_service.dart';
import '../utils/geo.dart';
import 'ar_camera_screen.dart';
import 'hunt_complete_screen.dart';

class ActiveHuntScreen extends StatefulWidget {
  const ActiveHuntScreen({super.key, required this.hunt});
  final Hunt hunt;
  @override
  State<ActiveHuntScreen> createState() => _ActiveHuntScreenState();
}

class _ActiveHuntScreenState extends State<ActiveHuntScreen> {
  final _svc = HuntService();
  final _loc = LocationService();
  List<Clue>? _clues;
  Position? _pos;
  StreamSubscription<Position>? _sub;
  LocStatus _status = LocStatus.ok;
  bool _busy = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      _clues = await _svc.clues(widget.hunt.id);
    } catch (e) {
      _loadError = e;
    }
    _status = await _loc.ensure();
    if (_status == LocStatus.ok) {
      _sub = _loc.stream().listen((p) => setState(() => _pos = p), onError: (_) => setState(() => _status = LocStatus.serviceOff));
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _openCamera(Clue clue) async {
    final method = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => ARCameraScreen(clue: clue)));
    if (method == null || _pos == null) return;
    setState(() => _busy = true);
    try {
      final r = await CompletionService().complete(
          huntId: widget.hunt.id, clueId: clue.id, lat: _pos!.latitude, lng: _pos!.longitude, accuracy: _pos!.accuracy, method: method);
      if (!mounted) return;
      FirebaseAnalytics.instance
          .logEvent(name: 'clue_completed', parameters: {'hunt_id': widget.hunt.id, 'method': method})
          .catchError((_) {});
      if (r.huntComplete) {
        FirebaseAnalytics.instance
            .logEvent(name: 'hunt_completed', parameters: {'hunt_id': widget.hunt.id, 'score': r.score})
            .catchError((_) {});
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HuntCompleteScreen(hunt: widget.hunt)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Clue found! Score ${r.score}')));
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Could not record this find.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Network error. Your progress is safe; try again.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: Text(widget.hunt.title)),
      body: _loadError != null
          ? const Center(child: Text('Could not load clues. Check your connection.'))
          : _clues == null
              ? const Center(child: CircularProgressIndicator())
              : StreamBuilder(
                  stream: _svc.progress(uid, widget.hunt.id),
                  builder: (context, snap) {
                    if (!snap.hasData || !snap.data!.exists) return const Center(child: CircularProgressIndicator());
                    final p = snap.data!.data()!;
                    final idx = (p['currentClueIndex'] as num).toInt();
                    if (idx >= _clues!.length) return const Center(child: Text('Hunt complete.'));
                    final clue = _clues![idx];
                    final pos = _pos;
                    final dist = pos == null ? null : haversineMeters(pos.latitude, pos.longitude, clue.lat, clue.lng);
                    final accurate = pos != null && pos.accuracy <= AppConfig.maxAccuracyM;
                    final inRange = dist != null && dist <= clue.radiusMeters;
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Clue ${idx + 1} of ${_clues!.length}', style: Theme.of(context).textTheme.titleMedium),
                        LinearProgressIndicator(value: idx / _clues!.length),
                        const SizedBox(height: 16),
                        Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(clue.text, style: Theme.of(context).textTheme.titleLarge))),
                        if (clue.hint.isNotEmpty) Text('Hint: ${clue.hint}'),
                        const SizedBox(height: 16),
                        if (_status != LocStatus.ok) Text(locMessage(_status), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        if (_status == LocStatus.ok && pos == null) const Text('Waiting for GPS...'),
                        if (dist != null) Text('Distance to target: ${dist.round()} m (accuracy +/-${pos!.accuracy.round()} m)'),
                        if (pos != null && !accurate) Text('GPS accuracy is low. Move to open sky and wait.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        if (dist != null && accurate && !inRange) Text('Get within ${clue.radiusMeters.round()} m to scan.'),
                        const Spacer(),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: (_busy || !inRange || !accurate) ? null : () => _openCamera(clue),
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('I am here: open camera'),
                          ),
                        ),
                      ]),
                    );
                  },
                ),
    );
  }
}