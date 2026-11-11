import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Reads a question and its choices aloud with the device's Arabic voice, for
/// children who still read slowly. Nothing is sent online: the phone or the
/// browser speaks by itself.
class ReadAloud {
  static FlutterTts? _tts;

  static Future<bool> speak(String text) async {
    try {
      final tts = _tts ??= FlutterTts();
      await tts.stop();
      await tts.setLanguage('ar');
      await tts.setSpeechRate(.45);
      await tts.speak(text);
      return true;
    } catch (error) {
      debugPrint('Read aloud unavailable: $error');
      return false;
    }
  }

  static Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  /// "Question. First choice, or second choice, or third choice."
  static String questionText(String question, Iterable<String> options) =>
      '$question. ${options.join('، أو ')}';
}

class ReadAloudButton extends StatelessWidget {
  /// Built when tapped, so it reads exactly what is on screen then.
  final String Function() text;
  final Color color;
  const ReadAloudButton({
    super.key,
    required this.text,
    this.color = const Color(0xFF35200D),
  });

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('read-aloud'),
    tooltip: 'اقرأ السؤال',
    iconSize: 30,
    color: color,
    icon: const Icon(Icons.volume_up_rounded),
    onPressed: () async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (!await ReadAloud.speak(text())) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Text('القراءة بالصوت غير متوفرة على هذا الجهاز.'),
          ),
        );
      }
    },
  );
}
