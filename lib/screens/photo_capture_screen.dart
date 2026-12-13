import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/hunt.dart';
import '../services/photo_service.dart';
import '../utils/overlay_compositor.dart';

class PhotoCaptureScreen extends StatefulWidget {
  const PhotoCaptureScreen({super.key, required this.hunt});
  final Hunt hunt;
  @override
  State<PhotoCaptureScreen> createState() => _PhotoCaptureScreenState();
}

class _PhotoCaptureScreenState extends State<PhotoCaptureScreen> {
  CameraController? _ctrl;
  String _overlay = 'badge';
  Uint8List? _result;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('none', 'No camera found');
      final c = CameraController(cams.first, ResolutionPreset.high, enableAudio: false);
      await c.initialize();
      if (!mounted) { await c.dispose(); return; }
      setState(() => _ctrl = c);
    } on CameraException catch (e) {
      setState(() => _error = 'Camera unavailable (${e.code}). Check the camera permission.');
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _capture() async {
    if (_ctrl == null || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await _ctrl!.takePicture();
      final bytes = await file.readAsBytes();
      final composed = await compositeOverlay(bytes, _overlay, widget.hunt.title);
      setState(() => _result = composed);
    } catch (e) {
      _snack('Could not capture the photo. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await PhotoService().save(png: _result!, huntId: widget.hunt.id, overlayId: _overlay);
      if (!mounted) return;
      _snack('Saved privately. Only you can see it.');
      Navigator.pop(context);
    } catch (e) {
      _snack('Upload failed. Your photo was not saved. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AR photo')),
      body: _result != null
          ? Column(children: [
              Expanded(child: Image.memory(_result!)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(child: OutlinedButton(onPressed: _busy ? null : () => setState(() => _result = null), child: const Text('Retake'))),
                  const SizedBox(width: 12),
                  Expanded(child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save (private)'))),
                ]),
              ),
            ])
          : Column(children: [
              Expanded(
                child: _error != null
                    ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                    : _ctrl == null
                        ? const Center(child: CircularProgressIndicator())
                        : CameraPreview(_ctrl!),
              ),
              Wrap(spacing: 8, children: [
                for (final id in overlayIds)
                  ChoiceChip(label: Text(id), selected: _overlay == id, onSelected: (_) => setState(() => _overlay = id)),
              ]),
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: (_ctrl == null || _busy) ? null : _capture,
                    icon: const Icon(Icons.photo_camera),
                    label: Text(_busy ? 'Working...' : 'Capture'),
                  ),
                ),
              ),
            ]),
    );
  }
}