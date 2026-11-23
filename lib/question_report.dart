import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online_firebase_options.dart';
import 'race_game.dart' show RaceQuestion;

/// "في خطأ بالسؤال؟": a player marks a question as wrong. Only the question
/// (its number and the start of its text) is sent, nothing about the player.
abstract final class QuestionReports {
  static const _key = 'reported_questions_v1';
  static const _dayKey = 'reports_today_v1';

  /// At most this many reports a day from one device.
  static const perDay = 15;

  /// Sends the report once per question on this device; true when sent now.
  static Future<bool> send(RaceQuestion question) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sent = prefs.getStringList(_key) ?? [];
      if (sent.contains(question.id)) return false;
      // A day's limit, so one device cannot flood the list.
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      final day = prefs.getStringList(_dayKey) ?? [];
      final count = day.isNotEmpty && day.first == today
          ? int.parse(day.last)
          : 0;
      if (count >= perDay) return false;
      await prefs.setStringList(_dayKey, [today, '${count + 1}']);
      final app = await OnlineFirebaseOptions.app();
      final auth = FirebaseAuth.instanceFor(app: app);
      if (auth.currentUser == null) {
        await auth.signInAnonymously().timeout(const Duration(seconds: 20));
      }
      final text = question.text;
      await FirebaseFirestore.instanceFor(app: app)
          .collection('question_reports')
          .add({
            'id': question.id.length > 20
                ? question.id.substring(0, 20)
                : question.id,
            'text': text.length > 150 ? text.substring(0, 150) : text,
            'at': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 20));
      await prefs.setStringList(
        _key,
        [...sent, question.id].take(500).toList(),
      );
      return true;
    } catch (error) {
      debugPrint('Question report failed: $error');
      return false;
    }
  }
}

/// A small link under an answered question: "⚠️ في خطأ بالسؤال؟".
class ReportQuestionButton extends StatefulWidget {
  final RaceQuestion question;
  final Color color;
  const ReportQuestionButton({
    super.key,
    required this.question,
    this.color = Colors.white70,
  });

  @override
  State<ReportQuestionButton> createState() => _ReportQuestionButtonState();
}

class _ReportQuestionButtonState extends State<ReportQuestionButton> {
  bool _sent = false;

  @override
  void didUpdateWidget(ReportQuestionButton old) {
    super.didUpdateWidget(old);
    if (old.question.id != widget.question.id) _sent = false;
  }

  // A small faded flag, no words: it stays out of the way on every
  // question, and is there for whoever notices a mistake.
  @override
  Widget build(BuildContext context) => _sent
      ? Padding(
          padding: const EdgeInsets.all(6),
          child: Text(
            'شكرًا! سنراجعه ✓',
            style: TextStyle(color: widget.color, fontSize: 12),
          ),
        )
      : IconButton(
          key: const ValueKey('report-question'),
          tooltip: 'في خطأ بالسؤال؟',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: widget.color.withValues(alpha: .45),
          onPressed: () {
            setState(() => _sent = true);
            unawaited(QuestionReports.send(widget.question));
          },
          icon: const Icon(Icons.outlined_flag),
        );
}
