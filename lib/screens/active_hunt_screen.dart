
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
  State<ActiveHuntScreen> createState() =>
      _ActiveHuntScreenState();
}

class _ActiveHuntScreenState extends State<ActiveHuntScreen> {
  final _svc = HuntService();
  final _loc = LocationService();

  List<Clue>? _clues;
  Position? _pos;
  StreamSubscription<Position>? _sub;

  LocStatus _status = LocStatus.ok;

  bool _busy = false;
  bool _reconnecting = false;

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

    if (!mounted) return;

    await _startLocation();
  }

  // Start or restart GPS updates.
  Future<void> _startLocation() async {
    if (!mounted || _reconnecting) return;

    setState(() {
      _reconnecting = true;
      _pos = null;
    });

    try {
      await _sub?.cancel();

      final status = await _loc.ensure();

      if (!mounted) return;

      setState(() {
        _status = status;
      });

      if (status == LocStatus.ok) {
        _sub = _loc.stream().listen(
          (p) {
            if (!mounted) return;

            setState(() {
              _pos = p;
              _status = LocStatus.ok;
            });
          },
          onError: (_) {
            if (!mounted) return;

            setState(() {
              _pos = null;
              _status = LocStatus.serviceOff;
            });
          },
          onDone: () {
            if (!mounted) return;

            setState(() {
              _pos = null;
              _status = LocStatus.serviceOff;
            });
          },
          cancelOnError: false,
        );
      }
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _pos = null;
        _status = LocStatus.serviceOff;
      });
    } finally {
      if (mounted) {
        setState(() {
          _reconnecting = false;
        });
      }
    }
  }

  // Preserve both client and server GPS safety limits.
  bool _isAccurate(Position? pos) {
    return pos != null &&
        pos.accuracy.isFinite &&
        pos.accuracy >= 0 &&
        pos.accuracy <= AppConfig.maxAccuracyM &&
        pos.accuracy <= 50;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _openCamera(Clue clue) async {
    if (_busy || _reconnecting) return;

    setState(() => _busy = true);

    try {
      final method = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => ARCameraScreen(clue: clue),
        ),
      );

      if (!mounted || method == null) return;

      // Obtain a fresh GPS reading after camera usage.
      Position freshPos;

      try {
        freshPos = await _loc.current().timeout(
          const Duration(seconds: 15),
        );
      } catch (_) {
        if (!mounted) return;

        setState(() {
          _pos = null;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'GPS unavailable. Wait for a reliable signal and try again.',
            ),
          ),
        );

        return;
      }

      if (!mounted) return;

      setState(() {
        _pos = freshPos;
        _status = LocStatus.ok;
      });

      // Recheck GPS accuracy before submitting completion.
      if (!_isAccurate(freshPos)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'GPS accuracy is too low. Wait in a safe, open area and try again.',
            ),
          ),
        );

        return;
      }

      // Recheck distance after returning from the camera.
      final distance = haversineMeters(
        freshPos.latitude,
        freshPos.longitude,
        clue.lat,
        clue.lng,
      );

      if (!distance.isFinite || distance > clue.radiusMeters) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'You are outside the target radius. Move closer only if it is safe.',
            ),
          ),
        );

        return;
      }

      final r = await CompletionService().complete(
        huntId: widget.hunt.id,
        clueId: clue.id,
        lat: freshPos.latitude,
        lng: freshPos.longitude,
        accuracy: freshPos.accuracy,
        method: method,
      );

      if (!mounted) return;

      FirebaseAnalytics.instance.logEvent(
        name: 'clue_completed',
        parameters: {
          'hunt_id': widget.hunt.id,
          'method': method,
        },
      ).catchError((_) {});

      if (r.huntComplete) {
        FirebaseAnalytics.instance.logEvent(
          name: 'hunt_completed',
          parameters: {
            'hunt_id': widget.hunt.id,
            'score': r.score,
          },
        ).catchError((_) {});

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                HuntCompleteScreen(hunt: widget.hunt),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Clue found! Score ${r.score}'),
          ),
        );
      }
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.message ?? 'Could not record this find.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Network error. Your progress is safe; try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.hunt.title),
      ),
      body: _loadError != null
          ? const Center(
              child: Text(
                'Could not load clues. Check your connection.',
              ),
            )
          : _clues == null
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : StreamBuilder(
                  stream: _svc.progress(uid, widget.hunt.id),
                  builder: (context, snap) {
                    if (!snap.hasData || !snap.data!.exists) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }

                    final p = snap.data!.data()!;
                    final idx =
                        (p['currentClueIndex'] as num).toInt();

                    if (idx >= _clues!.length) {
                      return const Center(
                        child: Text('Hunt complete.'),
                      );
                    }

                    final clue = _clues![idx];
                    final pos = _pos;

                    final dist = pos == null
                        ? null
                        : haversineMeters(
                            pos.latitude,
                            pos.longitude,
                            clue.lat,
                            clue.lng,
                          );

                    final accurate = _isAccurate(pos);

                    final inRange = dist != null &&
                        dist.isFinite &&
                        dist <= clue.radiusMeters;

                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Clue ${idx + 1} of ${_clues!.length}',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium,
                          ),

                          LinearProgressIndicator(
                            value: idx / _clues!.length,
                          ),

                          const SizedBox(height: 16),

                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                clue.text,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge,
                              ),
                            ),
                          ),

                          if (clue.hint.isNotEmpty)
                            Text('Hint: ${clue.hint}'),

                          const SizedBox(height: 16),

                          if (_status != LocStatus.ok)
                            Text(
                              locMessage(_status),
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .error,
                              ),
                            ),

                          if (_status == LocStatus.ok &&
                              pos == null)
                            const Text('Waiting for GPS...'),

                          if (dist != null &&
                              dist.isFinite &&
                              pos != null &&
                              pos.accuracy.isFinite)
                            Text(
                              'Distance to target: '
                              '${dist.round()} m '
                              '(accuracy +/-${pos.accuracy.round()} m)',
                            ),

                          if (pos != null && !accurate)
                            Text(
                              'GPS accuracy is low. Wait in a safe, open area.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .error,
                              ),
                            ),

                          if (dist != null &&
                              accurate &&
                              !inRange)
                            Text(
                              'Get within '
                              '${clue.radiusMeters.round()} m '
                              'to scan, if it is safe.',
                            ),

                          // Recovery for unavailable or noisy GPS.
                          if (_status != LocStatus.ok ||
                              pos == null ||
                              !accurate)
                            OutlinedButton.icon(
                              onPressed:
                                  (_reconnecting || _busy)
                                      ? null
                                      : _startLocation,
                              icon: const Icon(Icons.refresh),
                              label: Text(
                                _reconnecting
                                    ? 'Reconnecting GPS...'
                                    : 'Retry GPS',
                              ),
                            ),

                          const Spacer(),

                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: (
                                _busy ||
                                _reconnecting ||
                                _status != LocStatus.ok ||
                                !inRange ||
                                !accurate
                              )
                                  ? null
                                  : () => _openCamera(clue),
                              icon: const Icon(
                                Icons.photo_camera,
                              ),
                              label: Text(
                                _busy
                                    ? 'Processing...'
                                    : 'I am here: open camera',
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
