import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/hunt.dart';
import '../services/hunt_service.dart';
import '../services/location_service.dart';

class _ClueDraft {
  final text = TextEditingController();
  String type = 'landmark';
  double? lat, lng;
}

class CreateHuntScreen extends StatefulWidget {
  const CreateHuntScreen({super.key});
  @override
  State<CreateHuntScreen> createState() => _CreateHuntScreenState();
}

class _CreateHuntScreenState extends State<CreateHuntScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _desc = TextEditingController();
  final _clues = <_ClueDraft>[_ClueDraft()];
  int _difficulty = 2;
  double _radius = 500;
  double? _cLat, _cLng;
  bool _busy = false;
  final _loc = LocationService();

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _useLocation(void Function(double, double) set) async {
    final s = await _loc.ensure();
    if (s != LocStatus.ok) { _snack(locMessage(s)); return; }
    final p = await _loc.current();
    setState(() => set(p.latitude, p.longitude));
  }

  Future<void> _save({required bool publish}) async {
    if (!_form.currentState!.validate()) return;
    if (_cLat == null || _clues.any((c) => c.lat == null)) { _snack('Set the boundary center and a location for every clue.'); return; }
    setState(() => _busy = true);
    try {
      final svc = HuntService();
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final clues = [
        for (var i = 0; i < _clues.length; i++)
          Clue(id: '', order: i, text: _clues[i].text.text.trim(), targetType: _clues[i].type, lat: _clues[i].lat!, lng: _clues[i].lng!),
      ];
      final id = await svc.createDraft(uid: uid, title: _title.text.trim(), description: _desc.text.trim(), difficulty: _difficulty,
          centerLat: _cLat!, centerLng: _cLng!, radiusMeters: _radius, clues: clues);
      if (publish) await svc.publish(id);
      if (mounted) Navigator.pop(context);
    } on FirebaseFunctionsException catch (e) {
      _snack(e.message ?? 'Could not publish. Saved as a draft.');
    } catch (_) {
      _snack('Could not save. Check your connection.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create hunt')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => (v == null || v.trim().isEmpty || v.trim().length > 60) ? '1-60 characters' : null),
          TextFormField(controller: _desc, decoration: const InputDecoration(labelText: 'Description'), maxLines: 2),
          const SizedBox(height: 12),
          Text('Difficulty: $_difficulty'),
          Slider(value: _difficulty.toDouble(), min: 1, max: 5, divisions: 4, onChanged: (v) => setState(() => _difficulty = v.round())),
          Text('Boundary radius: ${_radius.round()} m'),
          Slider(value: _radius, min: 100, max: 3000, onChanged: (v) => setState(() => _radius = v)),
          OutlinedButton.icon(
            onPressed: () => _useLocation((a, b) { _cLat = a; _cLng = b; }),
            icon: const Icon(Icons.my_location),
            label: Text(_cLat == null ? 'Use my location as boundary center' : 'Center set (${_cLat!.toStringAsFixed(4)}, ${_cLng!.toStringAsFixed(4)})'),
          ),
          const Divider(height: 32),
          Text('Clues (in order)', style: Theme.of(context).textTheme.titleMedium),
          for (var i = 0; i < _clues.length; i++)
            Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
              TextFormField(controller: _clues[i].text, decoration: InputDecoration(labelText: 'Clue ${i + 1} text'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter clue text' : null),
              DropdownButtonFormField<String>(
  key: ObjectKey(_clues[i]),
  initialValue: _clues[i].type,
  items: [
    for (final t in ['landmark', 'sign', 'object'])
      DropdownMenuItem(value: t, child: Text(t)),
  ],
  onChanged: (v) => setState(() => _clues[i].type = v!),
  decoration: const InputDecoration(labelText: 'Target type'),
),
              Row(children: [
                Expanded(child: TextButton.icon(
                  onPressed: () => _useLocation((a, b) { _clues[i].lat = a; _clues[i].lng = b; }),
                  icon: const Icon(Icons.place),
                  label: Text(_clues[i].lat == null ? 'Stand at target, tap to set' : 'Location set'),
                )),
                if (_clues.length > 1) IconButton(onPressed: () => setState(() => _clues.removeAt(i)), icon: const Icon(Icons.delete_outline)),
              ]),
            ]))),
          if (_clues.length < 12) TextButton.icon(onPressed: () => setState(() => _clues.add(_ClueDraft())), icon: const Icon(Icons.add), label: const Text('Add clue')),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _save(publish: false), child: const Text('Save draft'))),
            const SizedBox(width: 12),
            Expanded(child: FilledButton(onPressed: _busy ? null : () => _save(publish: true), child: const Text('Validate and publish'))),
          ]),
        ]),
      ),
    );
  }
}
