import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import '../config.dart';
import '../models/hunt.dart';

/// Pops with 'camera' (ML Kit matched), 'manual' (player confirmed without a match, half points) or null.
class ARCameraScreen extends StatefulWidget {
  const ARCameraScreen({super.key, required this.clue});
  final Clue clue;
  @override
  State<ARCameraScreen> createState() => _ARCameraScreenState();
}

class _ARCameraScreenState extends State<ARCameraScreen> {
  // Labels accepted per target type. 'object' accepts any confident label.
  static const _accepted = <String, Set<String>>{
    'landmark': {'building', 'tower', 'monument', 'architecture', 'sculpture', 'statue', 'bridge', 'fountain', 'skyscraper', 'facade'},
    'sign': {'sign', 'signage', 'text', 'poster', 'street sign', 'banner', 'billboard'},
    'object': {},
  };
  CameraController? _ctrl;
  String? _error;
  String _msg = 'Point the camera at the target and tap Scan.';
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('none', 'No camera found');
      final c = CameraController(cams.first, ResolutionPreset.medium, enableAudio: false);
      await c.initialize();
      if (!mounted) { await c.dispose(); return; }
      setState(() => _ctrl = c);
    } on CameraException catch (e) {
      setState(() => _error = 'Camera unavailable (${e.code}). You can confirm manually for half points.');
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    if (_ctrl == null || _scanning) return;
    setState(() { _scanning = true; _msg = 'Scanning...'; });
    final labeler = ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: AppConfig.mlConfidence));
    try {
      final file = await _ctrl!.takePicture();
      final labels = await labeler.processImage(InputImage.fromFilePath(file.path));
      final names = labels.map((l) => l.label.toLowerCase()).toSet();
      final want = _accepted[widget.clue.targetType] ?? const <String>{};
      final match = want.isEmpty ? names.isNotEmpty : names.any(want.contains);
      final seen = labels.take(3).map((l) => '${l.label} ${(l.confidence * 100).round()}%').join(', ');
      if (match && mounted) {
        Navigator.pop(context, 'camera');
        return;
      }
      setState(() => _msg = 'No match. Saw: ${seen.isEmpty ? 'nothing recognizable' : seen}. Try another angle or better light.');
    } catch (e) {
      setState(() => _msg = 'Scan failed. Try again.');
    } finally {
      await labeler.close();
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _manual() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirm manually?'),
        content: const Text('Manual confirmation earns half points because nothing was verified by the camera.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop(context, 'manual');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Find: ${widget.clue.targetType}')),
      body: Column(children: [
        Expanded(
          child: _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
              : _ctrl == null
                  ? const Center(child: CircularProgressIndicator())
                  : CameraPreview(_ctrl!),
        ),
        Padding(padding: const EdgeInsets.all(12), child: Text(_msg)),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: _manual, child: const Text('Confirm manually'))),
            const SizedBox(width: 12),
            Expanded(child: FilledButton(onPressed: (_ctrl == null || _scanning) ? null : _scan, child: const Text('Scan'))),
          ]),
        ),
      ]),
    );
  }
}
