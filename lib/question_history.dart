import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which questions appeared in earlier local matches on this device,
/// so new matches show unseen questions first.
class QuestionHistory {
  static const _key = 'seen_questions_v1';
  static const _limit = 1500;

  final List<String> _seen;
  QuestionHistory._(this._seen);

  /// Oldest first.
  List<String> get seen => List.unmodifiable(_seen);

  static Future<QuestionHistory> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return QuestionHistory._(prefs.getStringList(_key) ?? []);
    } catch (_) {
      // Storage may be unavailable (private browsing, tests); play without it.
      return QuestionHistory._([]);
    }
  }

  Future<void> record(String normalizedText) async {
    _seen
      ..remove(normalizedText)
      ..add(normalizedText);
    if (_seen.length > _limit) _seen.removeRange(0, _seen.length - _limit);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _seen);
    } catch (_) {}
  }
}
