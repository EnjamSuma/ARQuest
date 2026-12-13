
import 'package:cloud_functions/cloud_functions.dart';

class QuestResult {
  QuestResult({
    required this.ok,
    this.huntId,
    this.reason,
    this.report,
    this.available,
    this.adaptedDifficulty,
    this.adaptationReason,
  });

  final bool ok;
  final String? huntId, reason;
  final Map<String, dynamic>? report;
  final int? available;
  final int? adaptedDifficulty;
  final String? adaptationReason;

  /// Plain-language explanation shown to the user.
  String get explanation {
    if (ok) {
      return 'Quest generated. Validator: solvable, '
          '0 prohibited locations.';
    }

    return switch (reason) {
      'insufficient_data' =>
        'Not enough known places nearby '
        '(found ${available ?? 0}). '
        'Try a larger radius or a curated hunt.',

      'no_route' =>
        'Could not build a route at this difficulty. '
        'Try a lower difficulty or a curated hunt.',

      'validation_failed' =>
        'The generated quest failed validation, '
        'so it was discarded. Try again or pick a curated hunt.',

      'poor_gps_accuracy' =>
        'GPS accuracy is too low. '
        'Wait in a safe, open area and try again.',

      _ =>
        'Could not generate a quest. '
        'Pick a curated hunt instead.',
    };
  }
}

class QuestService {
  Future<QuestResult> generate({
    required String templateId,
    required double lat,
    required double lng,
    required double radiusMeters,
    required int difficulty,
    required int clueCount,
    double? gpsAccuracy,
  }) async {
    final r = await FirebaseFunctions.instance
        .httpsCallable('generateQuest')
        .call({
      'templateId': templateId,
      'lat': lat,
      'lng': lng,
      'radiusMeters': radiusMeters,
      'difficulty': difficulty,
      'clueCount': clueCount,
      if (gpsAccuracy != null)
        'gpsAccuracy': gpsAccuracy,
    });

    final d = Map<String, dynamic>.from(r.data as Map);

    return QuestResult(
      ok: d['ok'] as bool,
      huntId: d['huntId'] as String?,
      reason: d['reason'] as String?,
      report: d['report'] == null
          ? null
          : Map<String, dynamic>.from(d['report'] as Map),
      available: (d['available'] as num?)?.toInt(),
      adaptedDifficulty:
          (d['adaptedDifficulty'] as num?)?.toInt(),
      adaptationReason:
          d['adaptationReason'] as String?,
    );
  }
}
