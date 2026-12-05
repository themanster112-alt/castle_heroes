import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'premium.dart';
import 'race_game.dart';

/// The paid version lets players choose the question sections of the castle
/// game. A choice needs [minSections] sections, and enough questions for
/// several matches (a match asks 14 questions of each player) in every
/// difficulty, so a choice never runs dry.
class Sections {
  static const minSections = 3;
  static const minQuestions = 140;
  static const minPerLevel = 20;
  static const _key = 'castle_sections_v1';

  /// The saved choice, or null (every section).
  static Future<Set<String>?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_key);
    return saved == null || saved.isEmpty ? null : saved.toSet();
  }

  static Future<void> save(Set<String>? sections) async {
    final prefs = await SharedPreferences.getInstance();
    if (sections == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setStringList(_key, sections.toList());
    }
  }

  /// The bank limited to [sections] (null keeps everything).
  static List<RaceQuestion> filter(
    List<RaceQuestion> bank,
    Set<String>? sections,
  ) => sections == null
      ? bank
      : bank.where((q) => sections.contains(q.category)).toList();

  /// Why [chosen] is not enough for [banks] (one per age in the match), or
  /// null when it is fine.
  static String? problem(Set<String> chosen, List<List<RaceQuestion>> banks) {
    if (chosen.length < minSections) {
      return 'اختر $minSections أقسام على الأقل';
    }
    for (final bank in banks) {
      final questions = filter(bank, chosen);
      if (questions.length < minQuestions) {
        return 'الأسئلة قليلة (${questions.length} من $minQuestions). '
            'أضف قسمًا آخر';
      }
      for (final level in [1, 2, 3]) {
        if (questions.where((q) => (q.level ?? 2) == level).length <
            minPerLevel) {
          return 'ينقص أسئلة ${['سهلة', 'متوسطة', 'صعبة'][level - 1]}. '
              'أضف قسمًا آخر';
        }
      }
    }
    return null;
  }
}

/// The sections row of the setup screens: a locked line for those who did not
/// buy, the chosen sections for those who did.
class SectionsRow extends StatelessWidget {
  final Set<String>? chosen;
  final int total;
  final VoidCallback onTap;
  const SectionsRow({
    super.key,
    required this.chosen,
    required this.total,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: Premium.owned,
    builder: (context, owned, _) {
      final count = owned ? (chosen?.length ?? total) : total;
      return Material(
        color: const Color(0xD909141C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: raceGold),
        ),
        child: ListTile(
          key: const ValueKey('sections-row'),
          onTap: onTap,
          leading: Icon(
            owned ? Icons.tune : Icons.lock_outline,
            color: raceGold,
          ),
          title: Text(
            chosen == null || !owned
                ? 'الأقسام: الكل ($total)'
                : 'الأقسام: $count من $total',
            style: const TextStyle(
              color: raceGold,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: owned ? null : const Text('ميزة للنسخة المدفوعة'),
          trailing: const Icon(Icons.expand_more, color: raceGold),
        ),
      );
    },
  );
}

/// The choosing sheet. [banks] are the banks of the ages in the match.
/// Returns the new choice (null = every section), or the same one when the
/// sheet is closed.
///
/// Without the paid version ([locked]) every section shows chosen and cannot
/// be changed; the button opens the paid version's page instead.
Future<Set<String>?> showSectionsSheet(
  BuildContext context, {
  required List<List<RaceQuestion>> banks,
  required Set<String>? current,
  bool locked = false,
}) async {
  final names = {
    for (final bank in banks)
      for (final q in bank) q.category,
  }.toList()..sort();
  final result = await showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      var chosen = <String>{...(locked ? names : (current ?? names))};
      return StatefulBuilder(
        builder: (context, setState) {
          final problem = Sections.problem(chosen, banks);
          final available = banks
              .map((bank) => Sections.filter(bank, chosen).length)
              .reduce((a, b) => a < b ? a : b);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    locked ? '🔒 أقسام الأسئلة' : 'أقسام الأسئلة',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (locked)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'كل الأقسام مفعّلة الآن. اختيار الأقسام التي تريدها '
                        'متاح في النسخة المدفوعة.',
                        key: ValueKey('sections-locked'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final name in names)
                            FilterChip(
                              key: ValueKey('section-$name'),
                              label: Text(name),
                              selected: chosen.contains(name),
                              onSelected: locked
                                  ? null
                                  : (on) => setState(
                                      () => on
                                          ? chosen.add(name)
                                          : chosen.remove(name),
                                    ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (!locked)
                    Text(
                      problem ?? 'الأسئلة المتاحة: $available',
                      key: const ValueKey('sections-status'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: problem == null
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFB3261E),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (!locked)
                        TextButton(
                          key: const ValueKey('sections-all'),
                          onPressed: () => setState(() => chosen = {...names}),
                          child: const Text('كل الأقسام'),
                        ),
                      const Spacer(),
                      FilledButton(
                        key: const ValueKey('sections-done'),
                        onPressed: locked
                            ? () => Navigator.pop(context, <String>{})
                            : problem == null
                            ? () => Navigator.pop(context, chosen)
                            : null,
                        child: Text(locked ? 'عن النسخة المدفوعة' : 'تم'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  // Closing the sheet by tapping outside keeps the choice as it was.
  if (result == null) return current;
  if (locked) {
    // The button of the locked sheet: tell about the paid version.
    if (context.mounted) await showPremiumDialog(context);
    return current;
  }
  return result.length == names.length ? null : result;
}
