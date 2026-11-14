import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which questions appeared in earlier matches (local and online),
/// so new matches show unseen questions first. Google players also keep a
/// copy in the cloud (see Account), so their devices share it.
class QuestionHistory {
  static const _key = 'seen_questions_v1';
  static const _limit = 1500;

  /// Called after the list changes (the cloud copy listens).
  static void Function(List<String> seen)? onSaved;

  static Future<QuestionHistory>? _shared;

  final List<String> _seen;
  QuestionHistory._(this._seen);

  /// Oldest first.
  List<String> get seen => List.unmodifiable(_seen);

  /// The device's history (one shared instance).
  static Future<QuestionHistory> load() => _shared ??= _read();

  /// Forgets the shared instance (tests).
  static void reset() => _shared = null;

  /// Forgets the seen questions on this device (account deletion).
  static Future<void> clear() async {
    _shared = null;
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }

  static Future<QuestionHistory> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return QuestionHistory._(prefs.getStringList(_key) ?? []);
    } catch (_) {
      // Storage may be unavailable (private browsing, tests); play without it.
      return QuestionHistory._([]);
    }
  }

  Future<void> record(String normalizedText) async {
    if (_seen.isNotEmpty && _seen.last == normalizedText) return;
    _seen
      ..remove(normalizedText)
      ..add(normalizedText);
    await _save();
  }

  /// Adds questions seen on another device: the ones missing here count as
  /// older than this device's own.
  Future<void> merge(List<String> other) async {
    final mine = _seen.toSet();
    final missing = other.where((text) => !mine.contains(text)).toSet();
    if (missing.isEmpty) return;
    _seen.insertAll(0, missing);
    await _save(notify: false);
  }

  Future<void> _save({bool notify = true}) async {
    if (_seen.length > _limit) _seen.removeRange(0, _seen.length - _limit);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _seen);
    } catch (_) {}
    if (notify) onSaved?.call(seen);
  }
}
