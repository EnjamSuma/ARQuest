import 'package:cloud_firestore/cloud_firestore.dart';

class Clue {
  Clue({required this.id, required this.order, required this.text, required this.targetType,
      required this.lat, required this.lng, this.radiusMeters = 30, this.hint = ''});
  final String id;
  final int order;
  final String text;
  final String targetType; // landmark | sign | object
  final double lat, lng, radiusMeters;
  final String hint;

  factory Clue.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Clue(
      id: d.id, order: (m['order'] as num).toInt(), text: m['text'] as String,
      targetType: m['targetType'] as String, lat: (m['lat'] as num).toDouble(),
      lng: (m['lng'] as num).toDouble(), radiusMeters: (m['radiusMeters'] as num? ?? 30).toDouble(),
      hint: (m['hint'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'order': order, 'text': text, 'targetType': targetType, 'lat': lat, 'lng': lng,
        'radiusMeters': radiusMeters, 'hint': hint,
      };
}

class Hunt {
  Hunt({required this.id, required this.ownerUid, required this.title, required this.description,
      required this.difficulty, required this.status, required this.centerLat, required this.centerLng,
      required this.radiusMeters, required this.clueCount, this.source = 'manual'});
  final String id, ownerUid, title, description, status, source;
  final int difficulty, clueCount;
  final double centerLat, centerLng, radiusMeters;

  factory Hunt.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Hunt(
      id: d.id, ownerUid: m['ownerUid'] as String, title: m['title'] as String,
      description: (m['description'] as String?) ?? '', difficulty: (m['difficulty'] as num).toInt(),
      status: m['status'] as String, centerLat: (m['centerLat'] as num).toDouble(),
      centerLng: (m['centerLng'] as num).toDouble(), radiusMeters: (m['radiusMeters'] as num).toDouble(),
      clueCount: (m['clueCount'] as num? ?? 0).toInt(), source: (m['source'] as String?) ?? 'manual',
    );
  }
}
