import 'package:cloud_functions/cloud_functions.dart';

class CompletionResult {
  CompletionResult({required this.alreadyCompleted, required this.status, required this.score});
  final bool alreadyCompleted;
  final String status;
  final int score;
  bool get huntComplete => status == 'complete';
}

class CompletionService {
  /// Server-authoritative. Throws FirebaseFunctionsException with a user-readable message on rejection.
  Future<CompletionResult> complete({
    required String huntId, required String clueId, required double lat, required double lng,
    required double accuracy, required String method, // 'camera' | 'manual'
  }) async {
    final r = await FirebaseFunctions.instance.httpsCallable('completeClue').call({
      'huntId': huntId, 'clueId': clueId, 'lat': lat, 'lng': lng, 'accuracy': accuracy, 'method': method,
    });
    final d = Map<String, dynamic>.from(r.data as Map);
    return CompletionResult(
        alreadyCompleted: d['alreadyCompleted'] as bool, status: d['status'] as String, score: (d['score'] as num).toInt());
  }
}
