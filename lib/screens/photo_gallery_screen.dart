import 'package:flutter/material.dart';
import '../services/photo_service.dart';

class PhotoGalleryScreen extends StatelessWidget {
  PhotoGalleryScreen({super.key});
  final _svc = PhotoService();

  Future<void> _confirmDelete(BuildContext context, String id, String path) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete photo?'),
        content: const Text('This deletes the file and its record. It cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _svc.delete(id, path);
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not delete. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My AR photos')),
      body: StreamBuilder(
        stream: _svc.mine(),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Could not load your photos.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!;
          if (docs.isEmpty) return const Center(child: Text('No photos yet. Finish a hunt and take one.'));
          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (_, i) {
              final d = docs[i].data();
              final shared = d['visibility'] == 'public';
              return Card(
                margin: const EdgeInsets.all(12),
                child: Column(children: [
                  Image.network(d['downloadUrl'] as String, errorBuilder: (_, __, ___) => const Padding(padding: EdgeInsets.all(24), child: Text('Image unavailable'))),
                  ListTile(
                    title: Text(shared ? 'Shared publicly' : 'Private (only you)'),
                    subtitle: Text('Overlay: ${d['overlayId']}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(value: shared, onChanged: (v) => _svc.setVisibility(docs[i].id, v ? 'public' : 'private')),
                      IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _confirmDelete(context, docs[i].id, d['storagePath'] as String)),
                    ]),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}