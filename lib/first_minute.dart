import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'player_profile.dart';

/// A new player starts playing at once under this name; the real name is
/// asked after the first stars.
const defaultHeroName = 'بطل القلعة';

const _askedKey = 'first_name_asked_v1';

/// After the first stage, once: "شو اسمك؟" (only while the player still has
/// the default name). "لاحقاً" keeps it; it is never asked twice.
Future<void> askNameOnce(BuildContext context) async {
  final profile = await ProfileStore.load();
  if (profile.name != defaultHeroName || profile.google) return;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_askedKey) ?? false) return;
  await prefs.setBool(_askedKey, true);
  if (!context.mounted) return;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _NameDialog(),
  );
  final clean = name?.trim() ?? '';
  if (clean.isEmpty) return;
  final saved = await ProfileStore.load();
  saved.name = clean.length > 20 ? clean.substring(0, 20) : clean;
  await ProfileStore.save(saved);
}

class _NameDialog extends StatefulWidget {
  const _NameDialog();
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('first-name-dialog'),
    title: const Text('أحسنت يا بطل! 🌟\nشو اسمك؟'),
    content: TextField(
      key: const ValueKey('first-name-field'),
      controller: _controller,
      maxLength: 20,
      autofocus: true,
      textInputAction: TextInputAction.done,
      onSubmitted: (value) => Navigator.pop(context, value),
      decoration: const InputDecoration(hintText: 'اكتب اسمك'),
    ),
    actions: [
      TextButton(
        key: const ValueKey('first-name-later'),
        onPressed: () => Navigator.pop(context),
        child: const Text('لاحقاً'),
      ),
      FilledButton(
        key: const ValueKey('first-name-save'),
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('حفظ'),
      ),
    ],
  );
}
