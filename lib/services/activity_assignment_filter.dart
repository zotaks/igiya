import '../models/models.dart';
import 'services.dart';

/// Filters only topics teachers explicitly configured for an activity.
/// Unconfigured/empty lesson selections keep their built-in word pool.
Future<List<Word>?> assignedActivityPool(String activity, List<Word> base) async {
  try {
    final data = await Services.api.assignedWordsFor(activity);
    final raw = data['by_topic'];
    if (raw is! Map || raw.isEmpty) return null;
    final selected = <int, Set<int>>{};
    for (final e in raw.entries) {
      final topicId = int.tryParse('${e.key}');
      if (topicId == null || e.value is! List) continue;
      selected[topicId] = (e.value as List).map((n) => (n as num).toInt()).toSet();
    }
    final filtered = base.where((w) => !selected.containsKey(w.topicId) || selected[w.topicId]!.contains(w.id)).toList();
    return filtered.isEmpty ? null : filtered;
  } catch (_) {
    // Offline practice must still work with bundled defaults.
    return null;
  }
}
